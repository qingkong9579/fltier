#!/bin/bash
# 用 sendevent 模拟「长按后拖动」。
#
# 为什么不用 `adb shell input swipe`：它一次性发完动作，中间没有停顿，
# DelayedMultiDragGestureRecognizer（长按约 500ms 才转为拖动）根本来不及
# 判定，所以永远拖不动。必须真的按住不动一段时间再移动。
#
# 用法：drag.sh X1 Y1 X2 Y2 [hold_ms] [steps]
DEV=/dev/input/event2
X1=$1; Y1=$2; X2=$3; Y2=$4
HOLD=${5:-900}
STEPS=${6:-14}

# 屏幕 1080x2400 -> ABS 0..32767
ax() { echo $(( $1 * 32767 / 1080 )); }
ay() { echo $(( $1 * 32767 / 2400 )); }

send() { adb shell "sendevent $DEV $1 $2 $3"; }

# 按下
send 3 57 1                 # ABS_MT_TRACKING_ID
send 3 53 $(ax $X1)         # ABS_MT_POSITION_X
send 3 54 $(ay $Y1)         # ABS_MT_POSITION_Y
send 1 330 1                # BTN_TOUCH down
send 0 0 0

# 按住不动，等长按识别
sleep $(echo "scale=2; $HOLD/1000" | bc)

# 分步移动
i=1
while [ $i -le $STEPS ]; do
  cx=$(( X1 + (X2 - X1) * i / STEPS ))
  cy=$(( Y1 + (Y2 - Y1) * i / STEPS ))
  send 3 53 $(ax $cx)
  send 3 54 $(ay $cy)
  send 0 0 0
  sleep 0.03
  i=$(( i + 1 ))
done

# 抬起
send 3 57 -1
send 1 330 0
send 0 0 0
echo done
