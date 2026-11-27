#!/bin/bash
# After `victory warm`: stop the app, move the pipeline book aside (loading it in a run costs ~4 GB), set the
# container back to running the game. Usage: after_warm.sh [cache dir under /sdcard/victory, default cache]
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"; C=/sdcard/victory/${1:-cache}
PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
bash scripts/stop.sh >/dev/null 2>&1
$A shell "mkdir -p $C/book; mv $C/pipelines/known-*.bin $C/book/ 2>/dev/null; wc -l $C/pipelines/warm-done.txt $C/pipelines/warm-bad.txt; ls $C/pipelines"
$PY -I scripts/gn_container.py CUSTOM_GAME_1002 'execArgs=run G:\game_scarlett_master.exe --execute --console series-s' >/dev/null
$A shell "su -c 'grep -o \"\\\"execArgs\\\":\\\"[^\\\"]*\\\"\" /data/data/app.gamenative/files/imagefs_shared/home/xuser-CUSTOM_GAME_1002/.container'"
