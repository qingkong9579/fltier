package top.sfunction.tier

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/**
 * 快捷设置磁贴。
 *
 * 按官方客户端的「遥控器」模式实现：磁贴不启停任何东西，只把用户的
 * 意图写成一条待办动作，然后交给应用执行。
 *
 * 为什么不让磁贴自己启动核心：`onClick` 返回后本 Service 可能被立即
 * 回收，而启动一个网络要加载 JNI、等 DHCP 分配、建立 TUN，这点时间
 * 根本做不完。更要紧的是启动逻辑会变成两份 —— 磁贴一份、应用一份，
 * 于是 DHCP 等待、残留实例清理、状态登记都得写两遍，漏一处就出现
 * 「通知亮了但应用显示未启动」。
 *
 * 现在只有一条路径：磁贴写动作 → 应用消费 → 走和界面按钮完全相同的
 * CoreController.start()/stop()。
 */
class EasyTierTileService : TileService() {

    companion object {
        private const val TAG = "EasyTierTileService"

        @Volatile
        private var activeInstance: EasyTierTileService? = null

        fun requestStateUpdate(context: Context) {
            val instance = activeInstance
            if (instance != null) {
                Handler(Looper.getMainLooper()).post { instance.refreshState() }
            } else {
                requestListeningState(
                    context,
                    ComponentName(context, EasyTierTileService::class.java),
                )
            }
        }
    }

    override fun onTileAdded() {
        super.onTileAdded()
        activeInstance = this
        refreshState()
    }

    override fun onDestroy() {
        if (activeInstance === this) activeInstance = null
        super.onDestroy()
    }

    override fun onStartListening() {
        super.onStartListening()
        activeInstance = this
        refreshState()
    }

    override fun onStopListening() {
        if (activeInstance === this) activeInstance = null
        super.onStopListening()
    }

    override fun onClick() {
        super.onClick()
        if (isLocked) unlockAndRun(::handleClick) else handleClick()
    }

    /** qsTile 未就绪时短暂重试，避免刷新被静默丢弃。 */
    private fun refreshState(retry: Int = 0) {
        val tile = qsTile
        if (tile == null) {
            if (retry < 5) {
                Handler(Looper.getMainLooper())
                    .postDelayed({ refreshState(retry + 1) }, 200)
            }
            return
        }
        val running = TileState.isRunning(this)
        tile.state = if (running) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.subtitle = if (running) {
            TileState.runningName(this).orEmpty()
        } else {
            getString(R.string.tile_inactive)
        }
        tile.updateTile()
    }

    private fun handleClick() {
        val running = TileState.isRunning(this)
        val action = if (running) TileState.ACTION_STOP else TileState.ACTION_START
        Log.i(TAG, "click, running=$running -> $action")

        // 先把意图落盘：onClick 返回后本 Service 可能马上被回收
        TileState.setPendingAction(this, action)

        // 立即给视觉反馈，不要等应用真的执行完
        qsTile?.apply {
            state = if (running) Tile.STATE_INACTIVE else Tile.STATE_ACTIVE
            updateTile()
        }

        // 交给应用执行。应用若在后台/未运行，拉起来由它消费这条动作，
        // 走的是和用户点界面按钮完全相同的启动路径。
        openApp()
    }

    private fun openApp() {
        val intent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        } ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val pendingIntent = PendingIntent.getActivity(
                this,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            startActivityAndCollapse(pendingIntent)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
