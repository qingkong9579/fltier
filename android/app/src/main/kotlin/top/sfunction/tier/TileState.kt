package top.sfunction.tier

import android.content.Context
import android.content.SharedPreferences
import com.easytier.jni.EasyTierJNI
import android.util.Log

/**
 * 磁贴与 Flutter 之间的共享状态。
 *
 * 之前两边的运行状态各自维护：磁贴看 `EasyTierVpnService.isServiceRunning`
 * （那只反映 Android 服务是否存活），Flutter 看自己的 `_running` 字段。
 * 于是出现两个必然的错位：
 *
 *   1. 磁贴停止时只停 VpnService，核心实例与 prefs 都还在，
 *      磁贴显示已停、实际核心仍在跑。
 *   2. 磁贴冷启动时自己 `runNetworkInstance`，Flutter 的 `_running`
 *      仍为 null，打开 APP 后状态错乱、也停不掉。
 *
 * 现在把"哪个网络在跑"收敛到一处：prefs 里的 `last_running_*`。
 * 磁贴的启停都走这里，并在停止时**同时**清理核心实例，
 * 使任何一方的操作都留下一致的状态。
 */
object TileState {
    private const val TAG = "TileState"
    private const val PREFS = "FlutterSharedPreferences"

    // shared_preferences 插件给键加 flutter. 前缀
    private const val KEY_ID = "flutter.last_running_id"
    private const val KEY_NAME = "flutter.last_running_name"
    private const val KEY_TOML = "flutter.last_running_toml"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** 上次运行的网络名；为空表示没有可恢复的配置。 */
    fun runningName(context: Context): String? =
        prefs(context).getString(KEY_NAME, null)?.takeIf { it.isNotEmpty() }

    fun runningToml(context: Context): String? =
        prefs(context).getString(KEY_TOML, null)?.takeIf { it.isNotEmpty() }

    fun hasConfig(context: Context): Boolean =
        runningName(context) != null && runningToml(context) != null

    /**
     * 是否真的在运行。
     *
     * 要求 VpnService 存活**且** prefs 里仍有运行中的网络：
     * 只判服务存活会把"核心已崩但服务还在"当成运行中，
     * 这正是磁贴显示与实际不符的来源之一。
     */
    fun isRunning(context: Context): Boolean =
        EasyTierVpnService.isServiceRunning && runningName(context) != null

    /**
     * 停止：清理核心实例 + 清 prefs。
     *
     * 这是磁贴与 Flutter 的 stop 共同收尾的地方。之前磁贴只 stopSelf，
     * 核心实例留着，下次再点就叠加出第二个实例。
     */
    fun markStopped(context: Context) {
        val name = runningName(context)
        if (name != null) {
            try {
                EasyTierJNI.deleteNetworkInstance(name)
                Log.i(TAG, "deleted core instance: $name")
            } catch (e: Exception) {
                // 实例可能已不存在，不是错误
                Log.w(TAG, "deleteNetworkInstance failed: ${e.message}")
            }
        }
        val editor = prefs(context).edit()
        editor.remove(KEY_ID)
        editor.remove(KEY_NAME)
        editor.remove(KEY_TOML)
        editor.apply()
        Log.i(TAG, "cleared running state")
    }
}
