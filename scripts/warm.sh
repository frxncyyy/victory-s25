#!/bin/bash
# Pipeline warm-up run on the phone: book back into pipelines/, container execArgs = warm, launch.
# Usage: warm.sh [cache dir under /sdcard/victory, default cache]. Afterwards: after_warm.sh <same dir>.
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"; C=/sdcard/victory/${1:-cache}
PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
$A shell "mv $C/book/known-*.bin $C/pipelines/ && rm -f $C/pipelines/warm-done.txt $C/pipelines/warm-bad.txt; ls $C/pipelines"
$PY -I scripts/gn_container.py CUSTOM_GAME_1002 "execArgs=warm --used --jobs 4" >/dev/null
bash scripts/launch.sh | tail -1
echo "AFTER IT ENDS: bash scripts/after_warm.sh ${1:-cache}  (else the next run warms again and loads the ~4 GB book)"
