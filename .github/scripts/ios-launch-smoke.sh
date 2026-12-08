#!/usr/bin/env bash
# 在最新 iOS runtime 的模擬器裝上 App、啟動後等 20 秒，程序不在或留下 crash report 就失敗。
# 用來擋「新 SDK 一啟動就被系統終止」這類問題（iOS 27 未採用 UIScene 即屬此類）。
# 用法：ios-launch-smoke.sh <Runner.app 路徑>
set -euo pipefail

APP_PATH=$1
BUNDLE_ID=tw.yujiantailuge.app

RUNTIME_JSON=$(xcrun simctl list runtimes -j | jq '[.runtimes[] | select(.platform=="iOS" and .isAvailable)] | sort_by(.version | split(".") | map(tonumber)) | last')
RUNTIME=$(echo "$RUNTIME_JSON" | jq -r .identifier)
DEVICE_TYPE=$(echo "$RUNTIME_JSON" | jq -r '[.supportedDeviceTypes[] | select(.productFamily=="iPhone")] | last | .identifier')
echo "runtime=$RUNTIME device=$DEVICE_TYPE"

UDID=$(xcrun simctl create launch-smoke "$DEVICE_TYPE" "$RUNTIME")
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID"
xcrun simctl install "$UDID" "$APP_PATH"

MARKER=$(mktemp)
# --console-pty 把 App 的 stdout／stderr 接出來，UIKit 終止 App 前印的原因會在這裡
CONSOLE=$(mktemp)
xcrun simctl launch --console-pty "$UDID" "$BUNDLE_ID" >"$CONSOLE" 2>&1 &
CONSOLE_PID=$!
# App 綁在 simctl 程序上，關掉它 App 也會結束，所以檢查完才關
trap 'kill "$CONSOLE_PID" 2>/dev/null || true' EXIT
sleep 20

# 模擬器的 crash report 寫在 host 的 DiagnosticReports，檔名不一定以 Runner 開頭，改用內容比對。
CRASH=$(find ~/Library/Logs/DiagnosticReports -type f -newer "$MARKER" -exec grep -l "$BUNDLE_ID" {} + 2>/dev/null | head -1 || true)
RUNNING=1
xcrun simctl spawn "$UDID" launchctl list | grep -q "UIKitApplication:$BUNDLE_ID" || RUNNING=0

if [ -z "$CRASH" ] && [ "$RUNNING" = 1 ]; then
  echo "App 在 ${RUNTIME} 啟動 20 秒後仍在執行"
  exit 0
fi

echo "::error::App 啟動失敗（程序仍在：${RUNNING}）"
if [ -n "$CRASH" ]; then
  echo "--- crash report：$CRASH"
  head -c 6000 "$CRASH"
fi
echo "--- App console"
tail -80 "$CONSOLE"
exit 1
