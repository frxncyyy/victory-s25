#!/bin/bash
# Start VIctory (GameNative custom game 1002) from adb, no taps. Container config: scripts/gn_container.py.
# Usage: launch.sh [extra args passed to victory after the base command are set in container execArgs]
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-R3CXC07ZCHW}"
$A shell am force-stop app.gamenative; sleep 1
$A shell "mkdir -p /sdcard/victory/logs"
$A logcat -c
$A shell am start -a app.gamenative.LAUNCH_GAME -n app.gamenative/.MainActivity --ei app_id 1002 --es game_source CUSTOM_GAME >/dev/null
echo "launched at $(date +%T)"
