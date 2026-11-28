package top.sfunction.tier

import com.easytier.jni.ConfigServerEventCallback
import com.easytier.jni.EasyTierJNI

import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 把 EasyTier 核心能力经 MethodChannel 暴露给 Dart。
 *
 * 设计原则：**通道只做转发**，不在这里做配置组装或状态轮询——那些留在 Dart 侧，
 * 这样界面逻辑与原生边界清晰，也便于单测。
 *
 * 所有方法都返回 `{ok: bool, ...}` 结构而不是抛异常：JNI 的失败是常态
 * （配置非法、实例已在跑），用返回值表达比异常更适合跨通道传输。
 */
class EasyTierBridge(private val activity: MainActivity) {

    companion object {
        const val CHANNEL = "top.sfunction.tier/core"
        private const val TAG = "EasyTierBridge"
    }

    private var configServerCallback: ConfigServerEventCallback? = null

    fun onMethodCall(
        context: android.content.Context?,
        call: MethodCall,
        result: MethodChannel.Result,
        emit: (String) -> Unit,
    ) {
        // 磁贴动作：纯 prefs 读写，不依赖核心
        if (call.method == "consumeTileAction") {
            val action = context?.let { TileState.consumePendingAction(it) }
            result.success(mapOf("ok" to true, "json" to action))
            return
        }

        // 通知统计不碰核心，放行到 native 检查之前：
        // 服务在跑但 native 尚未就绪时也该能刷新通知
        if (call.method == "pushStats") {
            EasyTierVpnService.pushStats(
                ip = call.argument<String>("ip"),
                peers = call.argument<Int>("peers") ?: 0,
                direct = call.argument<Int>("direct") ?: 0,
                upBps = call.argument<Double>("upBps") ?: 0.0,
                downBps = call.argument<Double>("downBps") ?: 0.0,
                uptimeSec = (call.argument<Number>("uptimeSec") ?: 0).toLong(),
            )
            result.success(mapOf("ok" to true))
            return
        }

        if (!EasyTierJNI.isNativeLoaded) {
            result.success(mapOf("ok" to false, "error" to "native library not loaded"))
            return
        }
        try {
            when (call.method) {
                "parseConfig" -> {
                    val config = call.argument<String>("config") ?: ""
                    result.success(mapOf("ok" to (EasyTierJNI.parseConfig(config) == 0)))
                }

                "runNetwork" -> {
                    val config = call.argument<String>("config") ?: ""
                    val code = EasyTierJNI.runNetworkInstance(config)
                    result.success(
                        mapOf(
                            "ok" to (code == 0),
                            "error" to if (code == 0) null else EasyTierJNI.getLastError(),
                        ),
                    )
                }

                "setTunFd" -> {
                    val name = call.argument<String>("instanceName") ?: ""
                    val fd = call.argument<Int>("fd") ?: -1
                    result.success(mapOf("ok" to (EasyTierJNI.setTunFd(name, fd) == 0)))
                }

                "deleteInstance" -> {
                    val name = call.argument<String>("instanceName") ?: ""
                    result.success(mapOf("ok" to (EasyTierJNI.deleteInstance(name) == 0)))
                }

                "retainSingle" -> {
                    val name = call.argument<String>("instanceName") ?: ""
                    result.success(mapOf("ok" to (EasyTierJNI.retainNetworkInstance(arrayOf(name)) == 0)))
                }

                "stopAll" -> {
                    result.success(mapOf("ok" to (EasyTierJNI.stopAllInstances() == 0)))
                }

                "collectInfos" -> {
                    val max = call.argument<Int>("maxLength") ?: (1 shl 20)
                    result.success(mapOf("ok" to true, "json" to EasyTierJNI.collectNetworkInfos(max)))
                }

                "listInstances" -> {
                    val max = call.argument<Int>("maxLength") ?: (1 shl 16)
                    result.success(mapOf("ok" to true, "json" to EasyTierJNI.listInstances(max)))
                }

                "callJsonRpc" -> {
                    val service = call.argument<String>("serviceName") ?: ""
                    val method = call.argument<String>("methodName") ?: ""
                    val domain = call.argument<String>("domainName")
                    val payload = call.argument<String>("payload") ?: "{}"
                    val out = EasyTierJNI.callJsonRpc(service, method, domain, payload)
                    result.success(mapOf("ok" to (out != null), "json" to out))
                }

                "startConfigServer" -> {
                    val url = call.argument<String>("url") ?: ""
                    val hostname = call.argument<String>("hostname")
                    val machineId = call.argument<String>("machineId") ?: ""
                    val secure = call.argument<Boolean>("secureMode") ?: false
                    configServerCallback = ConfigServerEventCallback { json -> emit(json) }
                    val code = EasyTierJNI.startConfigServerClient(
                        url, hostname, machineId, secure, configServerCallback,
                    )
                    result.success(mapOf("ok" to (code == 0)))
                }

                "stopConfigServer" -> {
                    configServerCallback = null
                    result.success(mapOf("ok" to (EasyTierJNI.stopConfigServerClient() == 0)))
                }

                "isConfigServerConnected" -> {
                    result.success(mapOf("ok" to EasyTierJNI.isConfigServerClientConnected()))
                }

                "lastError" -> result.success(mapOf("ok" to true, "error" to EasyTierJNI.getLastError()))

                // ---- VPN 服务 ----
                // 先问系统要授权（VpnService.prepare 返回非空即需要用户确认），
                // 授权后由 Dart 侧再调 startVpn。
                "prepareVpn" -> {
                    val intent = android.net.VpnService.prepare(activity)
                    if (intent == null) {
                        result.success(mapOf("ok" to true, "needsPermission" to false))
                    } else {
                        activity.pendingVpnResult = result
                        activity.launchVpnPermission(intent)
                    }
                }

                "startVpn" -> {
                    val instanceName = call.argument<String>("instanceName") ?: ""
                    val ipv4 = call.argument<String>("ipv4Address") ?: ""
                    val cidrs = call.argument<List<String>>("proxyCidrs") ?: emptyList()
                    val intent = android.content.Intent(activity, EasyTierVpnService::class.java).apply {
                        putExtra("instance_name", instanceName)
                        putExtra("ipv4_address", ipv4)
                        putStringArrayListExtra("proxy_cidrs", ArrayList(cidrs))
                    }
                    if (android.os.Build.VERSION.SDK_INT >= 26) {
                        activity.startForegroundService(intent)
                    } else {
                        activity.startService(intent)
                    }
                    result.success(mapOf("ok" to true))
                }

                "stopVpn" -> {
                    val intent = android.content.Intent(activity, EasyTierVpnService::class.java).apply {
                        putExtra("stop_vpn", true)
                    }
                    activity.startService(intent)
                    result.success(mapOf("ok" to true))
                }

                "isVpnRunning" -> result.success(
                    mapOf("ok" to true, "running" to EasyTierVpnService.isServiceRunning),
                )

                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            Log.e(TAG, "channel ${call.method} failed", e)
            result.success(mapOf("ok" to false, "error" to e.message))
        }
    }
}
