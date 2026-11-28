#!/bin/bash
# Start VIctory (GameNative custom game 1002) from adb, no taps. Container config: scripts/gn_container.py.
# Frees memory first (am kill-all: background processes only; lmkd MUST be running, else AMS deadlocks).
# Survival under memory pressure relies on the tuned lmkd thresholds (STATUS, phone changes 18:21); lmkd rejects
# LMK_PROCPRIO from clients other than system_server, so it cannot be told to spare us directly.
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
$A shell am force-stop app.gamenative; sleep 1
# leftovers reparented to init (a victory.exe whose main thread exited kept 1.8 GB GPU + RAM, 18:06-18:35)
$A push scripts/phone_kill_uid.sh /data/local/tmp/kill_uid.sh >/dev/null; $A shell "su -c 'sh /data/local/tmp/kill_uid.sh 10412'"; sleep 1
$A shell "su -c 'pkill -f vlaunch.exe; pkill -f wineserver; pkill -f oomguard; pkill -f lmkprot'" 2>/dev/null
$A push scripts/phone_lmkd_tune.sh /data/local/tmp/lmkd_tune.sh >/dev/null; $A shell "su -c 'sh /data/local/tmp/lmkd_tune.sh'"; $A shell am kill-all
$A shell "mkdir -p /sdcard/victory/logs; : > /sdcard/victory/keys.txt"
# Wine section files on tmpfs, not f2fs (STATUS 19:05); NO_WSTMPFS=1 skips it (post-reboot launch failures 15:24)
[ -n "$NO_WSTMPFS" ] || { $A push scripts/phone_wineserver_tmpfs.sh /data/local/tmp/wstmp.sh >/dev/null; $A shell "su -c 'sh /data/local/tmp/wstmp.sh'" | head -1; }
$A logcat -c
[ "${NO_LMKD:-0}" = 1 ] && echo "NO_LMKD ignored: stopping lmkd deadlocks ActivityManager (watchdog reboot 17:17, logs/reboot_20261127_173632)"
$A shell am start -a app.gamenative.LAUNCH_GAME -n app.gamenative/.MainActivity --ei app_id 1002 --es game_source CUSTOM_GAME >/dev/null
echo "launched at $(date +%T)"
