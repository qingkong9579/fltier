package com.easytier.jni

import android.util.Log

/**
 * EasyTier JNI 接口。
 *
 * **包名必须保持 `com.easytier.jni`**：`libeasytier_android_jni.so` 里的符号是
 * `Java_com_easytier_jni_EasyTierJNI_*`，JNI 符号包含完整包名。把类挪到别的
 * 包会得到 `UnsatisfiedLinkError: No implementation found`——实测如此。
 *
 * 要换包名就必须重新编译 .so（改 Rust 侧 `Java_com_easytier_jni_...` 导出），
 * 那是另一个量级的改动，所以这里沿用原包名。
 */
fun interface ConfigServerEventCallback {
    fun onEvent(eventJson: String)
}

object EasyTierJNI {
    private const val TAG = "EasyTierJNI"

    var isNativeLoaded = false
        private set

    init {
        try {
            System.loadLibrary("easytier_android_jni")
            isNativeLoaded = true
            Log.i(TAG, "native library loaded")
        } catch (e: UnsatisfiedLinkError) {
            Log.e(TAG, "native library failed: ${e.message}")
            isNativeLoaded = false
        }
    }

    @JvmStatic external fun setTunFd(instanceName: String, fd: Int): Int
    @JvmStatic external fun parseConfig(config: String): Int
    @JvmStatic external fun runNetworkInstance(config: String): Int
    @JvmStatic external fun retainNetworkInstance(instanceNames: Array<String>?): Int
    @JvmStatic external fun deleteNetworkInstance(instanceName: String): Int
    @JvmStatic external fun collectNetworkInfos(maxLength: Int): String?
    @JvmStatic external fun listInstances(maxLength: Int): String?
    @JvmStatic
    external fun callJsonRpc(
        serviceName: String,
        methodName: String,
        domainName: String?,
        payloadJson: String,
    ): String?

    @JvmStatic
    external fun startConfigServerClient(
        url: String,
        hostname: String?,
        machineId: String,
        secureMode: Boolean,
        callback: ConfigServerEventCallback?,
    ): Int

    @JvmStatic external fun stopConfigServerClient(): Int
    @JvmStatic external fun isConfigServerClientConnected(): Boolean
    @JvmStatic external fun getLastError(): String?

    @JvmStatic
    fun stopAllInstances(): Int = if (!isNativeLoaded) -1 else retainNetworkInstance(null)

    @JvmStatic
    fun deleteInstance(instanceName: String): Int =
        if (!isNativeLoaded) -1 else deleteNetworkInstance(instanceName)
}
