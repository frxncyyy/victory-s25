#!/bin/bash
# Phase B: one measured run. Scene = prologue gameplay start, standing idle at the cell window,
# from the first screenshot showing the "L Move around / R Move the camera" prompt, for MEASURE_S seconds.
# Usage: experiment.sh <label> [notes]     (container env must already be set; app stopped)
# Appends a row to logs/experiments.csv: time,label,exe_md5,driver,frames,mean_ms,median_ms,p95_ms,
#   gpu_peak_mb,rss_peak_mb,avail_min_mb,temp_start,temp_end,batt_start,batt_end,gameplay_at,notes
# Frame times: per-present CSV (container env VICTORY_FRAME_TIMES_FILE=H:\frametimes.csv), window aligned on the pull time.
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
S=${ADB_SERIAL:-192.168.178.132:5555}; A="adb -s $S"
LABEL=$1; NOTES=${2:-}; MEASURE_S=${MEASURE_S:-180}; MAX_WAIT_S=${MAX_WAIT_S:-1800}
OUT=logs/exp_${LABEL}_$(date +%Y%m%d_%H%M%S); mkdir -p $OUT
bt() { timeout 15 $A shell "dumpsys battery 2>/dev/null | grep -m1 '$1'" | tr -dc 0-9; }
# cool down: start only below 40.0 C (max 15 min wait)
[ -n "$NOCOOL" ] || for i in $(seq 1 30); do T=$(bt temperature); [ "${T:-999}" -lt 400 ] && break; echo "cooling: $T"; sleep 30; done
T0=$(bt temperature); B0=$(bt ' level')
[ "${B0:-0}" -lt 20 ] && { echo "battery $B0% < 20: abort"; exit 1; }
$A shell "rm -f /sdcard/victory/logs/mesa.log /sdcard/victory/frametimes.csv"
bash scripts/run_prologue.sh $MAX_WAIT_S > $OUT/run.txt 2>&1 &
RUN=$!
sleep 200
WD=""; GP=""; start=$(date +%s); SEEN=0
# Hold A in the background (the skip ring fills only over many frames) while every new screenshot is checked.
( while true; do bash scripts/key.sh Enter:20000 >/dev/null 2>&1; done ) & AH=$!
while [ $(( $(date +%s) - start )) -lt $MAX_WAIT_S ]; do
  grep -q "victory gone" $OUT/run.txt && { echo "victory gone before gameplay"; break; }
  # heat stop removed (user 15:21 "remove the heat guard"); phone_unthrottle.sh keeps the 115 C near-trip release.
  [ -z "$WD" ] && WD=$(grep -o 'logs/watch_[0-9_]*' $OUT/run.txt | head -1)
  if [ -n "$WD" ]; then
    FILES=($(ls $WD/*.png 2>/dev/null)); N=${#FILES[@]}
    for ((i=SEEN; i<N-1; i++)); do   # the newest file may still be being written
      # Two consecutive screenshots with the prompt (one alone gave false positives on the title scene, M19 14:09).
      if python -I scripts/prompt_detect.py "${FILES[$i]}" 2>/dev/null; then
        if [ "$PREV_HIT" = "$((i-1))" ]; then GP=$(date +%s); echo "prompt in ${FILES[$i]}"; break; fi
        PREV_HIT=$i
      fi
    done
    [ $N -gt 1 ] && SEEN=$((N-1)); [ -n "$GP" ] && break
  fi
  sleep 10
done
kill $AH 2>/dev/null; pkill -P $AH 2>/dev/null
if [ -n "$GP" ]; then
  echo "gameplay at $(date -d @$GP +%T)"; sleep $MEASURE_S
  PULLT=$(date +%s); $A pull /sdcard/victory/frametimes.csv $OUT/frametimes.csv >/dev/null
  cp "$(ls $WD/*.png | tail -1)" $OUT/end_shot.png
fi
T1=$(bt temperature); B1=$(bt ' level')
L=$($A shell "ls -t /sdcard/victory/logs/victory-*.log | head -1" | tr -d '\r')
$A shell "grep -E ' fps, ' $L" > $OUT/fps_lines.txt
MD5=$($A shell "su -c 'md5sum /data/data/app.gamenative/CustomGames/victory/victory.exe'" | cut -c1-8)
DRV=$(py -I scripts/gn_container.py CUSTOM_GAME_1002 2>/dev/null | tr ',' '\n' | grep -m1 '^version=' | cut -d= -f2)
bash scripts/stop.sh > /dev/null 2>&1; kill $RUN 2>/dev/null
python -I scripts/exp_stats.py "$OUT" "${GP:-0}" "${PULLT:-0}" "$MEASURE_S" "$LABEL" "$MD5" "$DRV" "$T0" "$T1" "$B0" "$B1" "$NOTES" | tee -a logs/experiments.csv
