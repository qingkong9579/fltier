package top.sfunction.tier

import com.easytier.jni.EasyTierJNI

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/**
 * 快捷设置磁贴，从原 Compose 版迁移。
 *
 * 关键设计（对齐上游 easytier #2511 与 TauriVpnService 的实践）：
 * `onClick` 返回后 TileService 可能**立即被回收**，所以这里不能依赖协程或
 * 延时任务。做法是先把意图同步落盘，再按当前进程能力分派：
 *
 * - 进程活着且 VPN 在跑 → 直接停
 * - 进程活着、未在跑 → 直接把上次的配置交给 VpnService
 * - 没有配置 → 拉起主界面并带上"去新建"标记
 * - 未授权 VPN → 拉起主界面走授权流程
 *
 * 配置与"上次运行"信息由 Flutter 侧维护，这里通过 SharedPreferences 读取
 * （Flutter 的 shared_preferences 插件默认写同名 prefs 文件，故键名要对齐）。
 */
class EasyTierTileService : TileService() {

    companion object {
        private const val TAG = "EasyTierTileService"
        private const val PREFS = "FlutterSharedPreferences"
        private const val KEY_LAST_RUNNING = "flutter.last_running_id"

        const val EXTRA_NAVIGATE_TO = "navigate_to"
        const val NAVIGATE_CREATE_NETWORK = "create_network"

        @Volatile
        private var activeInstance: EasyTierTileService? = null

        /** 状态变化时刷新磁贴：已绑定则直接刷新，否则请求系统重新 bind。 */
        fun requestStateUpdate(context: Context) {
            val instance = activeInstance
            if (instance != null) {
                Handler(Looper.getMainLooper()).post { instance.refreshState() }
            } else {
                requestListeningState(
                    context,
                    android.content.ComponentName(context, EasyTierTileService::class.java),
                )
            }
        }
    }

    override fun onTileAdded() {
        super.onTileAdded()
        activeInstance = this
        refreshState()
    }

    override fun onDestroy() {
        if (activeInstance === this) activeInstance = null
        super.onDestroy()
    }

    override fun onStartListening() {
        super.onStartListening()
        activeInstance = this
        refreshState()
    }

    override fun onStopListening() {
        if (activeInstance === this) activeInstance = null
        super.onStopListening()
    }

    override fun onClick() {
        super.onClick()
        if (isLocked) unlockAndRun(::handleClick) else handleClick()
    }

    /** qsTile 未就绪时短暂重试，避免刷新被静默丢弃。 */
    private fun refreshState(retry: Int = 0) {
        val tile = qsTile
        if (tile == null) {
            if (retry < 5) {
                Handler(Looper.getMainLooper())
                    .postDelayed({ refreshState(retry + 1) }, 200)
            }
            return
        }
        val running = EasyTierVpnService.isServiceRunning
        tile.state = if (running) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.subtitle = if (running) {
            instanceNameFromPrefs()
        } else {
            getString(R.string.tile_inactive)
        }
        tile.updateTile()
    }

    private fun handleClick() {
        // 运行状态以 VpnService 的静态标志为准：进程死亡即核心死亡，即视为停止
        val running = EasyTierVpnService.isServiceRunning
        Log.i(TAG, "tile click, running=$running")

        if (running) {
            startService(
                Intent(this, EasyTierVpnService::class.java).putExtra("stop_vpn", true),
            )
            // 核心实例的清理由主界面的 CoreController 完成；磁贴只负责停 VPN
            requestStateUpdate(this)
            return
        }

        val name = instanceNameFromPrefs()
        if (name == null) {
            Log.i(TAG, "no saved config, opening app to create one")
            openApp(navigateToCreate = true)
            return
        }

        if (VpnService.prepare(applicationContext) != null) {
            // 未授权：拉起主界面走授权，授权后用户再点一次磁贴即可
            Log.i(TAG, "VPN permission missing, opening app")
            openApp()
            return
        }

        // 有配置且已授权。冷启动场景下进程是死的，核心还没起，
        // 必须先 runNetwork 再由 VpnService 交出 fd —— 顺序反过来
        // setTunFd 会找不到实例而静默失败（上一版就是这个缺陷）。
        val toml = tomlFromPrefs()
        if (toml == null) {
            Log.w(TAG, "no saved TOML, cannot start core from tile")
            openApp()
            return
        }
        if (!EasyTierJNI.isNativeLoaded) {
            Log.e(TAG, "native library not loaded")
            openApp()
            return
        }
        val code = EasyTierJNI.runNetworkInstance(toml)
        if (code != 0) {
            Log.e(TAG, "runNetworkInstance failed: ${EasyTierJNI.getLastError()}")
            openApp()
            return
        }
        Log.i(TAG, "core started from tile for $name")

        val ipv4 = ipv4FromToml(toml)
        val intent = Intent(this, EasyTierVpnService::class.java).apply {
            putExtra("instance_name", name)
            putExtra("ipv4_address", ipv4)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        requestStateUpdate(this)
    }

    /** 读 Flutter 侧渲染好的 TOML，供冷启动时自己拉起核心。 */
    private fun tomlFromPrefs(): String? = getSharedPreferences(PREFS, MODE_PRIVATE)
        .getString("flutter.last_running_toml", null)
        ?.takeIf { it.isNotEmpty() }

    /**
     * 从 TOML 里取虚拟 IPv4。
     *
     * 不引第三方 TOML 解析器就为一个字段：这里只需要匹配 `ipv4 = "x/y"` 这一行，
     * 匹配不到就回落到默认网段——DHCP 模式下本来就没有 ipv4 行，用默认值正确。
     */
    private fun ipv4FromToml(toml: String): String {
        val m = Regex("""(?m)^\s*ipv4\s*=\s*"([^"]+)"""").find(toml)
        return m?.groupValues?.getOrNull(1) ?: "10.144.144.1/24"
    }

    /** 读 Flutter 侧记录的"上次运行网络名"。 */
    private fun instanceNameFromPrefs(): String? {
        // Flutter 的 shared_preferences 会加 flutter. 前缀
        val name = getSharedPreferences(PREFS, MODE_PRIVATE)
            .getString("flutter.last_running_name", null)
        return name?.takeIf { it.isNotEmpty() }
    }

    private fun openApp(navigateToCreate: Boolean = false) {
        val intent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            if (navigateToCreate) putExtra(EXTRA_NAVIGATE_TO, NAVIGATE_CREATE_NETWORK)
        } ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val pendingIntent = PendingIntent.getActivity(
                this,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            startActivityAndCollapse(pendingIntent)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
