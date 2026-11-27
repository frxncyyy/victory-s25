#!/bin/bash
# Start VIctory (GameNative custom game 1002) from adb, no taps. Container config: scripts/gn_container.py.
# Frees memory first (am kill-all: background processes only; lmkd MUST be running, else AMS deadlocks), then
# tells lmkd itself that every GameNative process (uid 10412) has oom_adj -800 (scripts/lmkprot, re-sent every 2 s
# for 1 h over lmkd's control socket) so lmkd kills other apps first. /proc oom_score_adj alone does not stop lmkd.
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
$A shell am force-stop app.gamenative; sleep 1
$A shell "su -c 'pkill -f vlaunch.exe; pkill -f wineserver; pkill -f oomguard; pkill -f lmkprot'" 2>/dev/null
$A shell "su -c 'setprop ctl.start lmkd'"; $A shell am kill-all
$A shell "mkdir -p /sdcard/victory/logs; : > /sdcard/victory/keys.txt"
[ -f logs/lmkprot ] && $A push logs/lmkprot /data/local/tmp/lmkprot >/dev/null
$A logcat -c
[ "${NO_LMKD:-0}" = 1 ] && echo "NO_LMKD ignored: stopping lmkd deadlocks ActivityManager (watchdog reboot 17:17, logs/reboot_20261127_173632)"
$A shell am start -a app.gamenative.LAUNCH_GAME -n app.gamenative/.MainActivity --ei app_id 1002 --es game_source CUSTOM_GAME >/dev/null
$A shell "su -c 'chmod 755 /data/local/tmp/lmkprot; setsid /data/local/tmp/lmkprot 10412 -800 2 3600 </dev/null >/data/local/tmp/lmkprot.log 2>&1 &'"
echo "launched at $(date +%T)"
