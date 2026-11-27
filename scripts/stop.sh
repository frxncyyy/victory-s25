#!/bin/bash
# Stop VIctory / Wine / GameNative cleanly enough (wineserver -k, then force-stop the app).
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
$A shell "su -c 'pkill -f victory.exe; pkill -f vlaunch.exe; pkill -f wineserver'" 2>/dev/null
sleep 1
$A shell am force-stop app.gamenative; $A push scripts/phone_kill_uid.sh /data/local/tmp/kill_uid.sh >/dev/null; $A shell "su -c 'sh /data/local/tmp/kill_uid.sh 10412'"
echo "stopped at $(date +%T)"
# restore lmkd if a run stopped it (scripts/launch.sh NO_LMKD=1)
$A shell "su -c 'setprop ctl.start lmkd; pkill -f oomguard; pkill -f lmkprot'" 2>/dev/null; echo "lmkd: $($A shell getprop init.svc.lmkd)"
