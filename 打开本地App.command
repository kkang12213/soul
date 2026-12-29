#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
apk="$PWD/alico-chat-flutter/build/app/outputs/flutter-apk/app-debug.apk"
if [[ ! -f "$apk" ]]; then
  echo '请按本地体验.md 先构建 lib/local.dart 调试包。' >&2
  exit 1
fi
./本地启动.command
sdk="$HOME/Library/Android/sdk"
adb="$sdk/platform-tools/adb"
serial=""
function findLocalPixel(){
  for candidate in $("$adb" devices | awk '/^emulator-.*device$/{print $1}'); do
    if "$adb" -s "$candidate" emu avd name | grep -q '^Pixel_7_API_35'; then serial="$candidate";return;fi
  done
}
findLocalPixel
if [[ -z "$serial" ]];then
  options=()
  if [[ "${1:-}" = --headless ]];then options=(-no-window -no-audio);fi
  nohup "$sdk/emulator/emulator" ${options[@]+"${options[@]}"} -avd Pixel_7_API_35 -camera-front emulated -camera-back emulated -no-snapshot -read-only >"$HOME/.local/share/soul-dev/preview.log" 2>&1 </dev/null &
  emulatorPid=$!
  for attempt in {1..90};do
    if ! kill -0 "$emulatorPid" 2>/dev/null;then echo "模拟器已退出，请检查 preview.log";exit 1;fi
    sleep 2
    findLocalPixel
    if [[ -n "$serial" ]];then break;fi
  done
fi
if [[ -z "$serial" ]];then echo 'Pixel_7_API_35 未启动';exit 1;fi
for attempt in {1..90};do
  if ! "$adb" -s "$serial" get-state >/dev/null;then echo "模拟器已断开";exit 1;fi
  if [[ "$("$adb" -s "$serial" shell getprop sys.boot_completed)" = 1 ]];then break;fi
  sleep 2
done
"$adb" -s "$serial" reverse tcp:14201 tcp:14201
"$adb" -s "$serial" reverse tcp:18388 tcp:18388
function installLocalPackage(){
local apk="$1" package="$2" installed
installed=$("$adb" -s "$serial" shell pm list packages -f "$package" | tr -d '\r' | sed -n 's/^package:\(.*\)=[^=]*$/\1/p')
if [[ -z "$installed" ]] || [[ "$("$adb" -s "$serial" shell sha256sum "$installed" | awk '{print $1}')" != "$(shasum -a 256 "$apk" | awk '{print $1}')" ]];then
  "$adb" -s "$serial" install -r "$apk"
else
  echo '已安装同一版本，跳过重复安装'
fi
}
installLocalPackage "$HOME/.local/share/soul-dev/ntfy/client.apk" io.heckel.ntfy
"$adb" -s "$serial" shell pm grant io.heckel.ntfy android.permission.POST_NOTIFICATIONS
installLocalPackage "$apk" com.example.alico_chat
"$adb" -s "$serial" shell am start -S com.example.alico_chat/.MainActivity
for attempt in {1..12};do
  if ! screen=$("$adb" -s "$serial" exec-out uiautomator dump /dev/tty);then
    sleep 2
    continue
  fi
  if [[ "$screen" == *兴趣匹配* ]];then echo "App 首页已加载";exit 0;fi
  if [[ "$screen" == *无法连接本地服务* ]];then break;fi
  sleep 2
done
echo '未确认首页就绪，请检查模拟器和本地服务' >&2
exit 1
