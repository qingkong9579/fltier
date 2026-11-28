package top.sfunction.tier

import com.easytier.jni.EasyTierJNI

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.ParcelFileDescriptor
import android.util.Log
import android.widget.RemoteViews
import kotlin.concurrent.thread

/**
 * VPN 前台服务，从原 Compose 版 `EasyTierVpnService` 迁移。
 *
 * 它做三件事，缺一不可：
 * 1. `Builder.establish()` 建 TUN，拿到 fd
 * 2. 把 fd 通过 `EasyTierJNI.setTunFd` 交给核心（核心配 `no_tun = true`，
 *    自己不建设备，完全依赖这里）
 * 3. 用前台服务保活——没有前台服务，进程会在核心启动期间被回收，
 *    VPN 永远起不来
 *
 * 注意 `EXTRA_HOLD` 的用途：磁贴或后台冷启动时，进程还没有任何系统可见
 * 组件，会立刻被回收。先以 hold 模式占住前台，等真实参数到达再建 TUN。
 */
class EasyTierVpnService : VpnService() {

    private var vpnInterface: ParcelFileDescriptor? = null
    private var isRunning = false
    private var instanceName: String? = null

    companion object {
        private const val TAG = "EasyTierVpnService"
        private const val CHANNEL_ID = "easytier_vpn"
        private const val NOTIFICATION_ID = 1001
        const val EXTRA_HOLD = "hold_vpn"

        /** 服务存活标志：磁贴等外部入口据此判定 VPN 是否在运行。 */
        @Volatile
        var isServiceRunning = false
            private set

        /** 当前实例；桥通过它把统计推给正在显示的通知。 */
        @Volatile
        private var instance: EasyTierVpnService? = null

        fun pushStats(
            ip: String?,
            peers: Int,
            direct: Int,
            upBps: Double,
            downBps: Double,
            uptimeSec: Long,
        ) {
            instance?.updateStats(ip, peers, direct, upBps, downBps, uptimeSec)
        }
    }

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "VPN Service created")
        instance = this
        isServiceRunning = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // 由 startForegroundService 启动时，必须**先** startForeground 再处理停止，
        // 否则会抛 ForegroundServiceDidNotStartInTimeException。
        startVpnForeground()

        val stopAction = intent?.getBooleanExtra("stop_vpn", false) ?: false
        if (stopAction) {
            Log.i(TAG, "Stop command received")
            // 只停服务本身。核心实例与 prefs 由发起方清理：
            // 遥控器模式下停止一定来自 CoreController.stop()，
            // 它已经调过 deleteInstance 并清空了状态。
            cleanup()
            stopSelf()
            return START_NOT_STICKY
        }

        if (intent?.getBooleanExtra(EXTRA_HOLD, false) == true && !isRunning) {
            instanceName = intent.getStringExtra("instance_name")
            Log.i(TAG, "Hold mode: protecting process while instance starts")
            return START_NOT_STICKY
        }

        val ipv4Address = intent?.getStringExtra("ipv4_address")
        val proxyCidrs = intent?.getStringArrayListExtra("proxy_cidrs") ?: arrayListOf()
        instanceName = intent?.getStringExtra("instance_name")

        if (ipv4Address == null || instanceName == null) {
            Log.e(TAG, "Missing params: ipv4=$ipv4Address instance=$instanceName")
            stopSelf()
            return START_NOT_STICKY
        }

        Log.i(TAG, "Starting VPN - IPv4: $ipv4Address, instance: $instanceName")
        updateForegroundNotification(instanceName!!)

        thread {
            try {
                setupVpnInterface(ipv4Address, proxyCidrs)
            } catch (t: Throwable) {
                Log.e(TAG, "VPN setup failed", t)
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    private fun startVpnForeground() {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    getString(R.string.notification_channel_vpn),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        startForeground(
            NOTIFICATION_ID,
            buildForegroundNotification(instanceName ?: ""),
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
        )
    }

    private fun updateForegroundNotification(instance: String) {
        getSystemService(NotificationManager::class.java)
            .notify(NOTIFICATION_ID, buildForegroundNotification(instance))
    }

    /** 最近一次由 Flutter 推送的运行数据，用于渲染通知正文。 */
    private data class Stats(
        val ip: String = "",
        val peers: Int = 0,
        val direct: Int = 0,
        val upBps: Double = 0.0,
        val downBps: Double = 0.0,
        val uptimeSec: Long = 0,
    )

    @Volatile
    private var stats = Stats()

    /**
     * 由 Flutter 在每次轮询后调用。
     *
     * 通知内容取自 Flutter 已经解析好的数据，而不是原生侧自己再轮询一遍
     * `collectNetworkInfos`：那份解析每 2 秒已经在做了，重复一遍纯属浪费。
     */
    fun updateStats(
        ip: String?,
        peers: Int,
        direct: Int,
        upBps: Double,
        downBps: Double,
        uptimeSec: Long,
    ) {
        stats = Stats(ip.orEmpty(), peers, direct, upBps, downBps, uptimeSec)
        if (isRunning) {
            updateForegroundNotification(instanceName.orEmpty())
        }
    }

    private fun buildForegroundNotification(instance: String): Notification {
        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        // 断开按钮：不打开 APP 也能停
        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, EasyTierVpnService::class.java).putExtra("stop_vpn", true),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val s = stats
        val name = if (instance.isNotEmpty()) instance else getString(R.string.app_name)

        // 标题：网络名 + 连接状态 + 对端数（单行可读）
        val peerPart = when {
            s.peers == 0 -> getString(R.string.notification_peers_none)
            s.direct > 0 && s.direct == s.peers ->
                getString(R.string.notification_peers_direct, s.direct)
            else -> getString(R.string.notification_peers_total, s.peers)
        }
        val title = "$name · $peerPart"

        // 折叠态一行：IP + 速率
        val collapsed = buildString {
            if (s.ip.isNotEmpty()) append(s.ip).append("  ·  ")
            append("↑ ").append(fmtRate(s.upBps))
            append("  ↓ ").append(fmtRate(s.downBps))
        }

        val builder = Notification.Builder(this, CHANNEL_ID)
        builder.setSmallIcon(R.mipmap.ic_launcher)
        builder.setContentTitle(title)
        builder.setContentText(collapsed)
        // 展开态用 RemoteViews：BigTextStyle 只有纯文本，
        // 无法给键名加粗、也无法让键名与键值分栏对齐
        builder.setCustomBigContentView(buildExpandedViews(title, s))
        builder.setContentIntent(contentIntent)
        builder.setOngoing(true)
        builder.setOnlyAlertOnce(true)
        builder.addAction(
            Notification.Action.Builder(
                null,
                getString(R.string.notification_disconnect),
                stopIntent,
            ).build(),
        )
        return builder.build()
    }

    /** 展开后的详情：键名加粗、键值常规，四行对齐。 */
    private fun buildExpandedViews(title: String, s: Stats): RemoteViews {
        val views = RemoteViews(packageName, R.layout.notification_expanded)

        // 自定义展开视图会整个替换系统标题，所以标题要在布局里自己画一遍
        views.setTextViewText(R.id.title, title)
        views.setTextViewText(R.id.value_ip, s.ip.ifEmpty { "—" })

        val peersText = when {
            s.peers == 0 -> "0"
            s.direct == s.peers -> "${s.peers}（全部直连）"
            s.direct == 0 -> "${s.peers}（全部中继）"
            else -> "${s.peers}（直连 ${s.direct} · 中继 ${s.peers - s.direct}）"
        }
        views.setTextViewText(R.id.value_peers, peersText)

        views.setTextViewText(
            R.id.value_speed,
            "↑ ${fmtRate(s.upBps)}  ·  ↓ ${fmtRate(s.downBps)}",
        )
        views.setTextViewText(
            R.id.value_uptime,
            if (s.uptimeSec > 0) fmtUptime(s.uptimeSec) else "—",
        )
        return views
    }

    private fun fmtRate(bps: Double): String = when {
        bps >= 1024 * 1024 -> String.format("%.1f MB/s", bps / 1024 / 1024)
        bps >= 1024 -> String.format("%.0f KB/s", bps / 1024)
        else -> String.format("%.0f B/s", bps)
    }

    private fun fmtUptime(sec: Long): String {
        val h = sec / 3600
        val m = (sec % 3600) / 60
        val s = sec % 60
        return if (h > 0) {
            String.format("%d:%02d:%02d", h, m, s)
        } else {
            String.format("%02d:%02d", m, s)
        }
    }

    private fun setupVpnInterface(ipv4Address: String, proxyCidrs: List<String>) {
        try {
            val (ip, networkLength) = parseIpv4Address(ipv4Address)
            val builder = Builder()
            builder.setSession("EasyTier VPN")
                .addAddress(ip, networkLength)
                .addDnsServer("223.5.5.5")
                .addDnsServer("114.114.114.114")
                // 排除自身，避免应用流量绕回自己的隧道
                .addDisallowedApplication(packageName)

            proxyCidrs.forEach { cidr ->
                runCatching {
                    val (routeIp, routeLength) = parseCidr(cidr)
                    builder.addRoute(routeIp, routeLength)
                    Log.d(TAG, "route $routeIp/$routeLength")
                }.onFailure { Log.w(TAG, "bad cidr $cidr", it) }
            }

            vpnInterface = builder.establish()
            if (vpnInterface == null) {
                Log.e(TAG, "establish() returned null")
                return
            }
            Log.i(TAG, "VPN interface created")

            instanceName?.let { name ->
                val fd = vpnInterface!!.fd
                val result = EasyTierJNI.setTunFd(name, fd)
                if (result == 0) {
                    Log.i(TAG, "TUN fd handed over: $fd")
                } else {
                    Log.e(TAG, "setTunFd failed: $result")
                }
            }

            isRunning = true
            while (isRunning && vpnInterface != null) {
                Thread.sleep(1000)
            }
        } catch (t: Throwable) {
            Log.e(TAG, "Error during VPN setup", t)
        } finally {
            cleanup()
        }
    }

    private fun parseIpv4Address(ipv4Address: String): Pair<String, Int> =
        if (ipv4Address.contains("/")) {
            val parts = ipv4Address.split("/")
            parts[0] to parts[1].toInt()
        } else {
            ipv4Address to 24
        }

    private fun parseCidr(cidr: String): Pair<String, Int> {
        val parts = cidr.split("/")
        require(parts.size == 2) { "invalid CIDR: $cidr" }
        return parts[0] to parts[1].toInt()
    }

    private fun cleanup() {
        isRunning = false
        vpnInterface?.close()
        vpnInterface = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        Log.i(TAG, "VPN cleaned up")
        // 通知 Flutter：隧道已停，让它收掉轮询。
        // 磁贴停止时没有界面参与，若不通知，UI 会一直轮询一个已死的实例，
        // 表现为"对端等页面卡住"。
        MainActivity.Notify.stopped()
    }

    override fun onDestroy() {
        super.onDestroy()
        cleanup()
        isServiceRunning = false
        if (instance === this) instance = null
    }
}
