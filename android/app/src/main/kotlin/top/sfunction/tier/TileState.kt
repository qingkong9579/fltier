package top.sfunction.tier

import android.content.Context
import android.content.SharedPreferences
import android.util.Log

/**
 * 磁贴与 Flutter 之间的待办动作。
 *
 * 磁贴**不再自己启停任何东西**。`onClick` 只做一件事：把想做的动作
 * 同步写进 prefs，然后让应用去执行。理由和官方客户端
 * （tauri-plugin-vpnservice）一致：
 *
 *   - `onClick` 返回后 TileService 可能被立即回收，而启动一个网络要
 *     加载 JNI、等 DHCP、建 TUN，远不是这点时间能做完的。
 *   - 更关键的是**启动逻辑只有一份**。之前磁贴自己调 runNetworkInstance，
 *     于是磁贴走一套、应用走另一套：DHCP 等待、残留实例清理、状态登记
 *     都要写两遍，漏一处就出现"通知亮了但应用显示未启动"。
 *
 * 现在磁贴只留一个动作标记，由 Flutter 的 CoreController 消费，
 * 走和用户点界面按钮完全相同的路径。
 */
object TileState {
    private const val TAG = "TileState"
    private const val PREFS = "FlutterSharedPreferences"

    /** 待执行动作：start / stop。取走后即清空。 */
    private const val KEY_PENDING_ACTION = "flutter.tile_pending_action"

    /** 正在运行的网络名，供磁贴显示副标题。由 Flutter 维护。 */
    private const val KEY_RUNNING_NAME = "flutter.last_running_name"

    const val ACTION_START = "start"
    const val ACTION_STOP = "stop"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun runningName(context: Context): String? =
        prefs(context).getString(KEY_RUNNING_NAME, null)?.takeIf { it.isNotEmpty() }

    /**
     * 记录待办动作。
     *
     * 用 `commit()` 而不是 `apply()`：`onClick` 返回后本 Service 可能
     * 立刻被回收，异步落盘会丢。
     */
    fun setPendingAction(context: Context, action: String) {
        prefs(context).edit().putString(KEY_PENDING_ACTION, action).commit()
        Log.i(TAG, "pending action -> $action")
    }

    /** 读取并清除。应用启动后调用一次。 */
    fun consumePendingAction(context: Context): String? {
        val prefs = prefs(context)
        val action = prefs.getString(KEY_PENDING_ACTION, null)
        if (action != null) {
            prefs.edit().remove(KEY_PENDING_ACTION).commit()
            Log.i(TAG, "consumed pending action: $action")
        }
        return action
    }

    /**
     * 是否在运行。
     *
     * 以 VpnService 存活为准：核心是进程内的 JNI 对象，服务在则核心在。
     * 不再额外核对 prefs —— 那正是过去状态对不上的来源之一。
     */
    fun isRunning(context: Context): Boolean = EasyTierVpnService.isServiceRunning
}
