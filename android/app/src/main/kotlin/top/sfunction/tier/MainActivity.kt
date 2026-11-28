package top.sfunction.tier

import android.os.Build

import android.content.pm.PackageManager

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var bridge: EasyTierBridge
    private lateinit var installer: UpdateInstaller
    private var eventSink: EventChannel.EventSink? = null

    /// VPN 授权请求的回调：`VpnService.prepare` 弹系统对话框后，结果从这里回来。
    var pendingVpnResult: MethodChannel.Result? = null

    /** 让 VpnService 在无 Activity 时也能把停机事件推给 Flutter。 */
    object Notify {
        @Volatile
        private var sink: EventChannel.EventSink? = null

        fun bind(s: EventChannel.EventSink?) {
            sink = s
        }

        fun stopped() {
            sink?.let { s ->
                android.os.Handler(android.os.Looper.getMainLooper()).post {
                    s.success("""{"event":"vpn_stopped"}""")
                }
            }
        }
    }

    companion object {
        const val EVENT_CHANNEL = "top.sfunction.tier/events"
        private const val VPN_PERMISSION_REQUEST = 0x5601
        private const val NOTIFICATION_PERMISSION_REQUEST = 0x5603
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        // 前台服务的常驻通知是用户查看连接状态的入口；
        // Android 13+ 不给权限时通知会被静默丢弃（实测 granted=false 时完全看不到）
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(
                arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                NOTIFICATION_PERMISSION_REQUEST,
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = EasyTierBridge(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EasyTierBridge.CHANNEL)
            .setMethodCallHandler { call, reply ->
                bridge.onMethodCall(this@MainActivity, call, reply) { json ->
                    runOnUiThread { eventSink?.success(json) }
                }
            }

        installer = UpdateInstaller(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UpdateInstaller.CHANNEL)
            .setMethodCallHandler { call, reply -> installer.onMethodCall(call, reply) }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(args: Any?, sink: EventChannel.EventSink?) {
                        eventSink = sink
                        Notify.bind(sink)
                    }

                    override fun onCancel(args: Any?) {
                        eventSink = null
                        Notify.bind(null)
                    }
                },
            )
    }

    /** 弹出系统 VPN 授权对话框。 */
    fun launchVpnPermission(intent: Intent) {
        startActivityForResult(intent, VPN_PERMISSION_REQUEST)
    }

    @Deprecated("FlutterActivity 仍走 onActivityResult")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == VPN_PERMISSION_REQUEST) {
            val reply = pendingVpnResult
            pendingVpnResult = null
            reply?.success(
                mapOf(
                    "ok" to (resultCode == RESULT_OK),
                    "needsPermission" to (resultCode != RESULT_OK),
                ),
            )
            return
        }
        if (::installer.isInitialized) {
            installer.onActivityResult(requestCode)
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }
}
