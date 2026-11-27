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
    }

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "VPN Service created")
        isServiceRunning = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // 由 startForegroundService 启动时，必须**先** startForeground 再处理停止，
        // 否则会抛 ForegroundServiceDidNotStartInTimeException。
        startVpnForeground()

        val stopAction = intent?.getBooleanExtra("stop_vpn", false) ?: false
        if (stopAction) {
            Log.i(TAG, "Stop command received")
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

    private fun buildForegroundNotification(instance: String): Notification {
        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = Notification.Builder(this, CHANNEL_ID)
        builder.setSmallIcon(R.mipmap.ic_launcher)
        builder.setContentTitle(getString(R.string.app_name))
        builder.setContentText(instance.ifEmpty { getString(R.string.vpn_running) })
        builder.setContentIntent(contentIntent)
        builder.setOngoing(true)
        return builder.build()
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
    }

    override fun onDestroy() {
        super.onDestroy()
        cleanup()
        isServiceRunning = false
    }
}
