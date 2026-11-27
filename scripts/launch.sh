#!/bin/bash
# Start VIctory (GameNative custom game 1002) from adb, no taps. Container config: scripts/gn_container.py.
# Frees memory first (am kill-all: background processes only), then keeps all GameNative processes protected
# from lmkd (oom_score_adj -900 re-applied every 1 s for 30 min; process-local, gone when they exit).
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
$A shell am force-stop app.gamenative; sleep 1
$A shell "su -c 'pkill -f vlaunch.exe; pkill -f wineserver; pkill -f oomguard'" 2>/dev/null
$A shell am kill-all
$A shell "mkdir -p /sdcard/victory/logs; : > /sdcard/victory/keys.txt"
cat > /tmp/oomguard.sh <<'EOF'
#!/system/bin/sh
# oomguard: keep every app.gamenative process (uid 10412: app, wine tree, victory.exe) at oom_score_adj -900
# for 30 min, re-applied every second (ActivityManager may reset the app's own value).
i=0; while [ $i -lt 1800 ]; do for P in $(ps -A -o PID,UID | awk '$2==10412{print $1}'); do echo -900 > /proc/$P/oom_score_adj 2>/dev/null; done; sleep 1; i=$((i+1)); done
EOF
$A push "$(cygpath -w /tmp/oomguard.sh)" /data/local/tmp/oomguard.sh >/dev/null
$A logcat -c
# NO_LMKD=1: stop lmkd for the run (kernel OOM killer still works; oomguard keeps our processes at -900). Revert: scripts/stop.sh
[ "${NO_LMKD:-0}" = 1 ] && $A shell "su -c 'setprop ctl.stop lmkd'" && echo "lmkd: $($A shell getprop init.svc.lmkd)"
$A shell am start -a app.gamenative.LAUNCH_GAME -n app.gamenative/.MainActivity --ei app_id 1002 --es game_source CUSTOM_GAME >/dev/null
$A shell "su -c 'setsid sh /data/local/tmp/oomguard.sh </dev/null >/dev/null 2>&1 &'"
echo "launched at $(date +%T)"
