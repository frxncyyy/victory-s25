#!/bin/bash
# Phase A proof (MANDATE: player-controlled prologue gameplay, correct rendering, no crash / device removal /
# low-memory kill within 10 minutes, >= 3 phone screenshots of different moments in evidence/).
# Usage: phase_a_proof.sh <series_config_line_file>   (one config line "<label>|<edits>|<settings>", app stopped,
# exe/driver already deployed). Runs experiment.sh with MEASURE_S=600 and, once gameplay is detected:
#  - copies a phone screenshot to evidence/ at +0, +150, +300, +450, +600 s,
#  - moves the player / camera a little at +200 s and +400 s (Left/Right arrows) so the shots differ,
#  - afterwards writes logs/phase_a_<time>/proof.txt: process alive, victory log errors/device removal,
#    lmkd/am_kill lines for app.gamenative during the window, temperatures.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1 ADB_SERIAL=${ADB_SERIAL:-192.168.178.132:5555}
A="adb -s $ADB_SERIAL"; PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
CFG=$1; IFS='|' read -r LABEL EDITS SETTINGS < "$CFG"
OUT=logs/phase_a_$(date +%Y%m%d_%H%M%S); mkdir -p $OUT
bash scripts/stop.sh >/dev/null 2>&1
$PY -I scripts/gn_container.py CUSTOM_GAME_1002 $EDITS < /dev/null > /dev/null || { echo "env edit failed"; exit 1; }
SET=/sdcard/victory/data/7952987A/storage/settings/settings.xml
if [ "$SETTINGS" = "low" ]; then $A shell "cp /sdcard/victory/settings_low_phone.xml $SET" < /dev/null; fi
T0=$(date +%s); $A logcat -c < /dev/null
MEASURE_S=600 NOCOOL=1 bash scripts/experiment.sh "PhaseA-$LABEL" "$EDITS settings=$SETTINGS" > $OUT/experiment.txt 2>&1 < /dev/null &
EXP=$!
# wait for gameplay detection
until grep -q "gameplay at" $OUT/experiment.txt 2>/dev/null; do sleep 10; kill -0 $EXP 2>/dev/null || { echo "experiment ended before gameplay" | tee $OUT/proof.txt; exit 1; }; done
GP=$(date +%s); echo "gameplay detected $(date +%T)" | tee -a $OUT/proof.txt
WD=$(ls -td logs/watch_* | head -1)
shot() { f=$(ls $WD/*.png | tail -2 | head -1); cp "$f" "evidence/$(date +%Y%m%d_%H%M)_PhaseA_${LABEL}_$1.png"; echo "shot $1 $(date +%T) <- $f" | tee -a $OUT/proof.txt; }
for t in 0 150 300 450 590; do
  while [ $(( $(date +%s) - GP )) -lt $t ]; do sleep 5; done
  shot "t${t}s"
  [ $t = 150 ] && { sleep 50; bash scripts/key.sh Left:1500 < /dev/null; echo "moved Left $(date +%T)" >> $OUT/proof.txt; }
  [ $t = 300 ] && { sleep 100; bash scripts/key.sh Right:1500 < /dev/null; echo "moved Right $(date +%T)" >> $OUT/proof.txt; }
done
wait $EXP
{
  echo "=== experiment result"; tail -3 $OUT/experiment.txt
  L=$($A shell "ls -t /sdcard/victory/logs/victory-*.log | head -1" < /dev/null | tr -d '\r')
  echo "=== victory log: $L"; $A shell "grep -cE 'device removed|DEVICE_LOST|exited with' $L; grep -E 'device removed|exited with' $L | tail -3" < /dev/null
  echo "=== vkd3d device lost lines"; $A shell "grep -c DEVICE_LOST /sdcard/victory/logs/vkd3d.log" < /dev/null
  echo "=== lmkd / am_kill for app.gamenative since start"; $A shell "logcat -d -b events | grep -iE 'am_kill.*gamenative|am_low_memory'; logcat -d | grep -iE 'lowmemorykiller|lmkd.*Kill' | grep -i gamenative" < /dev/null
  echo "=== kernel oom"; $A shell "su -c 'dmesg | grep -iE \"oom-kill|Killed process\" | tail -5'" < /dev/null
  echo "=== window: gameplay $(date -d @$GP +%T) to $(date +%T) = $(( $(date +%s) - GP )) s"
} >> $OUT/proof.txt 2>&1
echo "proof written: $OUT/proof.txt"
