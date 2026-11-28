#!/bin/bash
# Deploy one built exe as the phone's victory.exe (app must be stopped). Usage: deploy_exe.sh <name in razda-dev/target/diag>
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"; G=/data/data/app.gamenative/CustomGames/victory; CTX=u:object_r:app_data_file:s0:c156,c257,c512,c768
SRC="C:/Users/Pluto/Documents/work/razda-dev/target/diag/$1"
[ -f "$SRC" ] || { echo "no such exe: $SRC"; exit 1; }
$A push "$SRC" /data/local/tmp/victory.exe >/dev/null || exit 1
$A shell "su -c 'cat /data/local/tmp/victory.exe > $G/victory.exe; chown 10412:10412 $G/victory.exe; chcon $CTX $G/victory.exe; chmod 700 $G/victory.exe; md5sum $G/victory.exe'"
