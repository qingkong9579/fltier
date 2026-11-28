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
    // 从未启动过时，用 Flutter 预先渲染好的候选配置
    private const val KEY_LAUNCH_NAME = "flutter.launch_name"
    private const val KEY_LAUNCH_TOML = "flutter.launch_toml"
    private const val KEY_LAUNCH_ID = "flutter.launch_id"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** 上次运行的网络名；为空表示没有可恢复的配置。 */
    fun runningName(context: Context): String? =
        prefs(context).getString(KEY_NAME, null)?.takeIf { it.isNotEmpty() }

    fun runningToml(context: Context): String? =
        prefs(context).getString(KEY_TOML, null)?.takeIf { it.isNotEmpty() }

    /**
     * 可启动的配置。
     *
     * 优先级由 Flutter 侧在写入时决定（上次成功启动的 > 排列第一的），
     * 这里只按 running_* 优先、launch_* 兜底的顺序读：running_* 是
     * 真正的"正在运行"记录，比预渲染的候选更新鲜。
     */
    fun launchName(context: Context): String? =
        runningName(context)
            ?: prefs(context).getString(KEY_LAUNCH_NAME, null)?.takeIf { it.isNotEmpty() }

    fun launchToml(context: Context): String? =
        runningToml(context)
            ?: prefs(context).getString(KEY_LAUNCH_TOML, null)?.takeIf { it.isNotEmpty() }

    fun hasLaunchConfig(context: Context): Boolean =
        launchName(context) != null && launchToml(context) != null

    fun hasConfig(context: Context): Boolean = hasLaunchConfig(context)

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
    /**
     * 磁贴启动成功后登记运行状态。
     *
     * Flutter 的 CoreController 靠 last_running_id 判断"当前在跑哪个网络"，
     * 而这个键原先只有应用内 start() 才写。磁贴自己起核心时不写，
     * 于是打开应用看到的是"未启动"——核心在跑、通知也亮着，界面却说不通。
     *
     * id 取自 Flutter 预先存下的候选配置，与 runningName/Toml 同源。
     */
    fun markStarted(context: Context) {
        val editor = prefs(context).edit()
        val id = prefs(context).getString(KEY_LAUNCH_ID, null)
        if (id != null) editor.putString(KEY_ID, id)
        // 已运行即"上次运行"，把候选提升为正式记录
        prefs(context).getString(KEY_LAUNCH_NAME, null)?.let {
            editor.putString(KEY_NAME, it)
        }
        prefs(context).getString(KEY_LAUNCH_TOML, null)?.let {
            editor.putString(KEY_TOML, it)
        }
        editor.apply()
        Log.i(TAG, "marked started")
    }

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
