#!/bin/bash
# Deploy victory.exe (+ vlaunch.exe, victory.toml, d3dcompiler_47.dll) into GameNative's custom-game folder.
# Usage: deploy.sh [diag|release]
export MSYS_NO_PATHCONV=1
PROFILE=${1:-diag}
SRC=${VICTORY_SRC:-victory}   # work tree under Documents/work: victory (upstream base) or razda-dev (RAZDA4A-XEN port)
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
ROOT='C:\Users\Pluto\Documents\ccc'
G=/data/data/app.gamenative/CustomGames/victory
CTX=u:object_r:app_data_file:s0:c156,c257,c512,c768
$A push "C:\\Users\\Pluto\\Documents\\work\\$SRC\\target\\$PROFILE\\victory.exe" /data/local/tmp/victory.exe >/dev/null || exit 1
$A push "$ROOT\\scripts\\probe\\vlaunch.exe" /data/local/tmp/vlaunch.exe >/dev/null || exit 1
$A push "$ROOT\\configs\\victory.toml" /data/local/tmp/victory.toml >/dev/null || exit 1
$A shell "su -c 'for f in victory.exe vlaunch.exe victory.toml; do cat /data/local/tmp/\$f > $G/\$f; chown 10412:10412 $G/\$f; chcon $CTX $G/\$f; done; chmod 700 $G/*.exe; md5sum $G/victory.exe $G/vlaunch.exe'"
