package top.sfunction.tier

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.os.Bundle
import android.util.Log
import com.easytier.jni.EasyTierJNI

/**
 * 磁贴的中转 Activity。
 *
 * 磁贴不能在 `onClick` 里直接启停：`onClick` 返回后 TileService 可能被
 * 立即回收，而此时进程才刚开始加载 JNI、起前台服务，很容易静默失败
 * ——实测"磁贴点击无反应"。
 *
 * FlClash 用的是同一个办法：磁贴只调 `startActivityAndCollapse` 打开一个
 * 透明 Activity，由它在完整进程上下文里把启停做完再 `finish()`。
 * 顺带还有两个好处：面板会真正收起；任何失败都能记进日志。
 */
class QuickActionActivity : Activity() {

    companion object {
        private const val TAG = "QuickActionActivity"
        const val EXTRA_ACTION = "quick_action"
        const val ACTION_TOGGLE = "toggle"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 透明、无动画：用户只感到面板收起，看不到这个页面
        overridePendingTransition(0, 0)
        handle(intent)
        finish()
        overridePendingTransition(0, 0)
    }

    private fun handle(intent: Intent?) {
        if (intent?.getStringExtra(EXTRA_ACTION) != ACTION_TOGGLE) return
        try {
            toggle()
        } catch (t: Throwable) {
            Log.e(TAG, "quick action failed", t)
        }
    }

    private fun toggle() {
        // 以共享状态为准，与磁贴、VpnService 用同一判据
        if (TileState.isRunning(this)) {
            Log.i(TAG, "toggle -> stop")
            TileState.markStopped(this)
            startService(
                Intent(this, EasyTierVpnService::class.java).putExtra("stop_vpn", true),
            )
            EasyTierTileService.requestStateUpdate(this)
            return
        }

        val name = TileState.launchName(this)
        val toml = TileState.launchToml(this)
        if (name == null || toml == null) {
            Log.i(TAG, "no saved config, opening app")
            openApp()
            return
        }
        if (VpnService.prepare(applicationContext) != null) {
            Log.i(TAG, "VPN permission missing, opening app")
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
        Log.i(TAG, "core started for $name")

        val vpn = Intent(this, EasyTierVpnService::class.java).apply {
            putExtra("instance_name", name)
            putExtra("ipv4_address", resolveIpv4(toml))
        }
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            startForegroundService(vpn)
        } else {
            startService(vpn)
        }
        // 登记运行态，否则打开应用会看到"未启动"
        TileState.markStarted(this)
        EasyTierTileService.requestStateUpdate(this)
    }

    /**
     * 决定交给 VpnService 的地址。
     *
     * TOML 里有 ipv4 就用它；DHCP 模式下没有这一行，地址要等核心跟网络
     * 协商完才有。此时直接用默认网段会让 tun0 完全没有到对端的路由
     * （对端在 10.126.126.0/24，tun 却在 10.144.144.0/24），访问对端
     * 报 Network is unreachable。所以先等核心把地址定下来。
     */
    private fun resolveIpv4(toml: String): String {
        val fromToml = ipv4FromToml(toml)
        if (fromToml != null) return fromToml

        // DHCP：最多等 3 秒
        repeat(15) {
            Thread.sleep(200)
            val ip = virtualIpv4FromCore()
            if (ip != null) {
                Log.i(TAG, "dhcp address from core: $ip")
                return ip
            }
        }
        Log.w(TAG, "dhcp address not available, falling back")
        return "10.144.144.1/24"
    }

    /** 从 collectNetworkInfos 里取本机 virtual_ipv4。 */
    private fun virtualIpv4FromCore(): String? {
        val raw = try {
            EasyTierJNI.collectNetworkInfos(1 shl 20)
        } catch (e: Exception) {
            return null
        } ?: return null

        // 只取 "virtual_ipv4" 里第一个 addr 的数值，避免为此引入 JSON 库
        val addr = Regex(""""addr"\s*:\s*(\d+)""").find(raw)?.groupValues?.getOrNull(1)
            ?: return null
        val len = Regex(""""network_length"\s*:\s*(\d+)""").find(raw)?.groupValues?.getOrNull(1)
            ?: return null
        val v = addr.toLongOrNull() ?: return null
        val prefix = len.toIntOrNull() ?: return null
        val ip = listOf(24, 16, 8, 0).joinToString(".") { shift ->
            ((v shr shift) and 0xFF).toString()
        }
        return "$ip/$prefix"
    }

    /** 只取 [network_identity] 段内的 ipv4；没有则返回 null（DHCP）。 */
    private fun ipv4FromToml(toml: String): String? {
        val section = toml.indexOf("[network_identity]")
        val body = if (section >= 0) toml.substring(section) else toml
        val m = Regex("""(?m)^\s*ipv4\s*=\s*"([^"]+)"""").find(body)
        return m?.groupValues?.getOrNull(1)
    }

    private fun openApp() {
        val intent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        } ?: return
        startActivity(intent)
    }
}
