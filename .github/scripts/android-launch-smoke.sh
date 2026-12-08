#!/usr/bin/env bash
# 在已開機的 Android 模擬器裝上 APK、啟動後等 20 秒，程序不在或 crash buffer 有本 App 就失敗。
# 用法：android-launch-smoke.sh <apk 路徑>
set -euo pipefail

APK_PATH=$1
PACKAGE=tw.yujiantailuge.app

echo "api=$(adb shell getprop ro.build.version.sdk | tr -d '\r') abi=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
adb install -r "$APK_PATH"
adb logcat -c
adb shell monkey -p "$PACKAGE" -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 20

PID=$(adb shell pidof "$PACKAGE" | tr -d '\r' || true)
CRASH=$(adb logcat -b crash -d | grep -F "$PACKAGE" || true)

if [ -n "$PID" ] && [ -z "$CRASH" ]; then
  echo "App 啟動 20 秒後仍在執行（pid ${PID}）"
  exit 0
fi

echo "::error::App 啟動失敗（pid：${PID:-無}）"
echo "--- crash buffer"
adb logcat -b crash -d | tail -80
echo "--- logcat（AndroidRuntime／flutter）"
adb logcat -d -s AndroidRuntime:E flutter:V | tail -60
exit 1
