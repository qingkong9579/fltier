package top.sfunction.tier

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// 安装更新包。
///
/// 单独成一个通道而不是塞进 `EasyTierBridge`：那个桥负责内核与 VPN，
/// 与「装一个 apk」无关，混在一起会让两个职责互相牵制。
///
/// Android 8+ 要求用户显式授予「安装未知应用」权限，这里拆成两步：
/// `canInstall` 查询当前状态，`install` 在必要时引导用户去授权。
class UpdateInstaller(private val activity: MainActivity) {

    companion object {
        const val CHANNEL = "top.sfunction.tier/update"
        private const val REQUEST_INSTALL = 0x5602
    }

    /// 等待用户从「安装未知应用」设置页返回的结果。
    private var pendingResult: MethodChannel.Result? = null
    private var pendingApkPath: String? = null

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canInstall" -> result.success(canInstall())
            "install" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("bad_args", "缺少 apk 路径", null)
                    return
                }
                install(path, result)
            }
            else -> result.notImplemented()
        }
    }

    /// 是否已获得安装未知来源应用的权限。
    private fun canInstall(): Boolean =
        activity.packageManager.canRequestPackageInstalls()

    private fun install(path: String, result: MethodChannel.Result) {
        val file = File(path)
        if (!file.exists()) {
            result.error("missing", "安装包不存在：$path", null)
            return
        }

        if (!canInstall()) {
            // 记下请求，等用户从设置页回来再继续（见 onActivityResult）
            pendingResult = result
            pendingApkPath = path
            activity.startActivityForResult(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${activity.packageName}"),
                ),
                REQUEST_INSTALL,
            )
            return
        }

        launchInstaller(file, result)
    }

    private fun launchInstaller(file: File, result: MethodChannel.Result) {
        try {
            // 通过 FileProvider 暴露：私有目录的 file:// URI 在 Android 7+ 会被拒绝
            val uri: Uri = FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.fileprovider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("install_failed", e.message ?: "无法启动安装器", null)
        }
    }

    /// 从设置页返回后继续安装。
    fun onActivityResult(requestCode: Int) {
        if (requestCode != REQUEST_INSTALL) return
        val result = pendingResult ?: return
        val path = pendingApkPath
        pendingResult = null
        pendingApkPath = null

        if (canInstall() && path != null) {
            val file = File(path)
            if (file.exists()) {
                launchInstaller(file, result)
                return
            }
        }
        result.success(false)
    }
}
