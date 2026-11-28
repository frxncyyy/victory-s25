#!/bin/bash
# Runs scripts/pc_compare.ps1 <mode> and holds A (with release gaps) from game start to the end. Log: logs/pc_cmp_<mode>.txt
cd "$(dirname "$0")/.."; M=${1:-phone}; L=logs/pc_cmp_$M${TAG:+_$TAG}.txt; W=/c/Users/Pluto/Documents/work
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/pc_compare.ps1 -Mode $M -Seconds ${SECS:-900} ${ADD:+-Add "$ADD"} ${SKIPSH:+-SkipShaders} ${TAG:+-Tag $TAG} ${NOWD:+-NoMemWatchdog} ${EXE:+-ExeName $EXE} ${CACHEDIR:+-CacheDir $CACHEDIR} > $L 2>&1 &
P=$!
until grep -q "^pid \|not started" $L 2>/dev/null; do kill -0 $P 2>/dev/null || break; sleep 2; done
bash scripts/pc_keys.sh --hold-enter & H=$!
wait $P; touch $W/pc_keys.stop; wait $H 2>/dev/null; cat $L | tail -4
