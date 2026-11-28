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
 * 快捷设置磁贴。
 *
 * 运行状态以 [TileState]（prefs 里的 last_running_*）为准，不再用
 * "VpnService 是否存活"代替。两条进入路径：
 *
 * - 进程活着且网络在跑 → 停止：**同时**清核心实例与 prefs
 * - 进程死了（冷启动） → 自己起核心，再交 fd 给 VpnService，
 *   并保持 prefs 一致，使 Flutter 打开时看到的就是真实状态
 *
 * 之前这里有两个缺陷，对应"磁贴状态与实际不符"和"磁贴开启后打开
 * APP 状态错乱"：停止时只 stopSelf 不清理核心；冷启动时自己起核心
 * 却不更新 prefs，Flutter 的 `_running` 仍是 null。
 */
class EasyTierTileService : TileService() {

    companion object {
        private const val TAG = "EasyTierTileService"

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
        val running = TileState.isRunning(this)
        tile.state = if (running) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.subtitle = if (running) {
            TileState.runningName(this).orEmpty()
        } else {
            getString(R.string.tile_inactive)
        }
        tile.updateTile()
    }

    private fun handleClick() {
        val running = TileState.isRunning(this)
        Log.i(TAG, "tile click, running=$running")

        if (running) {
            stopVpn()
            return
        }

        if (!TileState.hasConfig(this)) {
            Log.i(TAG, "no saved config, opening app to create one")
            openApp(navigateToCreate = true)
            return
        }

        if (VpnService.prepare(applicationContext) != null) {
            // 未授权：拉起主界面走授权，授权后用户再点一次磁贴
            Log.i(TAG, "VPN permission missing, opening app")
            openApp()
            return
        }

        startVpn()
    }

    /** 停止：清核心实例、清 prefs、停服务。三者缺一都会留下错位状态。 */
    private fun stopVpn() {
        TileState.markStopped(this)
        startService(
            Intent(this, EasyTierVpnService::class.java).putExtra("stop_vpn", true),
        )
        requestStateUpdate(this)
        Log.i(TAG, "stopped from tile")
    }

    private fun startVpn() {
        val name = TileState.runningName(this)
        val toml = TileState.runningToml(this)
        if (name == null || toml == null) {
            openApp()
            return
        }
        if (!EasyTierJNI.isNativeLoaded) {
            Log.e(TAG, "native library not loaded")
            openApp()
            return
        }

        // 冷启动场景进程是死的，核心还没起：必须先 runNetwork 再交 fd，
        // 顺序反了 setTunFd 会找不到实例而静默失败。
        val code = EasyTierJNI.runNetworkInstance(toml)
        if (code != 0) {
            Log.e(TAG, "runNetworkInstance failed: ${EasyTierJNI.getLastError()}")
            openApp()
            return
        }
        Log.i(TAG, "core started from tile for $name")

        val intent = Intent(this, EasyTierVpnService::class.java).apply {
            putExtra("instance_name", name)
            putExtra("ipv4_address", ipv4FromToml(toml))
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        requestStateUpdate(this)
    }

    /**
     * 从 TOML 取虚拟 IPv4。
     *
     * `(?m)^ipv4` 会命中任意段里的同名字段，所以限定在 `[network_identity]`
     * 之后取值；拿不到时回落到默认网段（DHCP 模式下本来就没有 ipv4 行）。
     */
    private fun ipv4FromToml(toml: String): String {
        val section = toml.indexOf("[network_identity]")
        val body = if (section >= 0) toml.substring(section) else toml
        val m = Regex("""(?m)^\s*ipv4\s*=\s*"([^"]+)"""").find(body)
        return m?.groupValues?.getOrNull(1) ?: "10.144.144.1/24"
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
