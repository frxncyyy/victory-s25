#!/bin/bash
# Stop VIctory / Wine / GameNative cleanly enough (wineserver -k, then force-stop the app).
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-R3CXC07ZCHW}"
$A shell "su -c 'pkill -f victory.exe; pkill -f vlaunch.exe; pkill -f wineserver'" 2>/dev/null
sleep 1
$A shell am force-stop app.gamenative
echo "stopped at $(date +%T)"
