#!/bin/bash
# Phase B: run a list of one-variable configs, each N times (default 2), on top of a fixed base env.
# Usage: phaseb_series.sh <series_file>   (lines: "<label>|<env edits for gn_container, space-separated>|<settings.xml: base|low>")
# Every run: app stopped, env reset to BASE + the line's edits, settings.xml placed, experiment.sh (cooling, gameplay
# detection, MEASURE_S s idle, per-frame CSV) → logs/experiments.csv. Stops on a 45 C / 20 % guard inside experiment.sh.
cd "$(dirname "$0")/.."
export ADB_SERIAL=${ADB_SERIAL:-192.168.178.132:5555} MSYS_NO_PATHCONV=1
A="adb -s $ADB_SERIAL"; PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
SET=/sdcard/victory/data/7952987A/storage/settings/settings.xml
RUNS=${RUNS:-2}; export MEASURE_S=${MEASURE_S:-180}
# Base = the Phase A config with the darkness fix (M9d), exe victory-int2.exe (cc154848, deployed), store cache-razda-nd-int2.
BASE="env+=VICTORY_CARD_BUFFERS=1 env+=VICTORY_CARD_BUFFERS_MIN_MB=1000000 env-=VICTORY_PRESSURE_AVAIL_MB env-=VICTORY_LIST_SHED_CALLS env+=VICTORY_WINDOW_KB=64 env-=VICTORY_BVH_BUILDER env-=VICTORY_AMBIENT_RT env+=VICTORY_AMBIENT=0.8 env+=VICTORY_INT_HANDLES=2 env+=VICTORY_MESH_POISON=1 env+=VICTORY_INT_VIEWS_FLOAT=1 env+=VICTORY_INT_TEXTURES_TYPELESS=1 env-=VICTORY_BACK_WATCH env-=VICTORY_ROOT_MISS env+=TU_DEBUG=sysmem env+=VICTORY_FRAME_TIMES_FILE=H:\\frametimes.csv env+=VICTORY_CACHE_DIR=H:\\cache-razda-nd-int2 env+=VICTORY_COMPUTE_WAIT_MS=60000"
# Switches tried by earlier lines are reset to their base value before each line (list them here).
RESETS="env-=VICTORY_GPU_TIMING env-=TU_CS_STATS env-=TU_LEAN_COMPUTE env-=TU_MESH_LEAN env-=TU_INDIRECT_ZERO_BASE env-=IR3_CONST_SUBGROUP env-=TU_MESH_CCHE_ONLY env-=TU_MESH_INDIRECT_BATCH env-=TU_MESH_INDIRECT_BATCH_MAX env-=VICTORY_EVERY_PIPELINES env-=VICTORY_AMBIENT_EVERY env-=VICTORY_SLEEP0_YIELD env-=VICTORY_TABLE_MEMO env-=VICTORY_VIDEO_MEMORY_MS env-=VICTORY_MESH_AS_COMPUTE_FILTER env-=VICTORY_MESH_AS_COMPUTE_VB env-=VICTORY_MESH_AS_COMPUTE_KEEP_RUNS env-=VICTORY_MESH_AS_COMPUTE_MERGE env-=VICTORY_MESH_AS_COMPUTE_REFRESH_PRE env-=VICTORY_SKIP_INDEP_BARRIERS fexcorePreset=COMPATIBILITY env-=WINEDEBUG env-=TU_MESH_INDEXED env-=TU_MESH_BARRIER env-=TU_MESH_RING env-=MESA_GPU_TRACES env-=MESA_GPU_TRACEFILE env-=VICTORY_INPLACE_REMAKE env-=VICTORY_CARD_SPANS env-=VICTORY_TARGETS_AT_SCALE env-=VICTORY_RENDER_SCALE_FORCE env-=VICTORY_MESH_AS_COMPUTE env-=VICTORY_PS_EARLY_FAULTS env+=VICTORY_GUARD_HOT=1500 env+=VICTORY_GUARD_HOT_SLACK_MS=200 env+=VICTORY_WATCH_REST=100 env+=VICTORY_INPLACE=0 env+=VICTORY_INPLACE_VIEWS=1 env-=VICTORY_INPLACE_TELL env-=VICTORY_WINDOW_UNION env-=VICTORY_SNAPSHOT_FRESH_MB env-=VICTORY_LIST_IDLE_TRIM_S env+=VICTORY_IDLE_LISTS=32 env+=TU_CS_KEEP_MAX_KB=1024 env-=VICTORY_TEXTURE_ROOM_PERCENT env-=VICTORY_SCRATCH_SPARE_MB env-=VICTORY_SEND_SPARE_MB env-=VICTORY_KEEP_FREED env-=VICTORY_TEXTURE_KEEP_PERCENT env-=VICTORY_STAGING_IDLE_MS env-=VICTORY_WINDOW_IDLE_MS env+=VICTORY_LAND_THREADS=4 env-=VICTORY_RENDER_SCALE env-=VICTORY_OUTPUT_ANY env+=VICTORY_OUTPUT=1280x720 env+=VICTORY_LATE_WAIT_LISTS=32 env-=VICTORY_THIN env-=VICTORY_THIN_CAP env-=VICTORY_THIN_THREADS env-=VICTORY_WC_NO_BACK env-=VICTORY_WC_NO_BACK_HOST env-=VICTORY_PORT_DESCRIPTORS env-=VICTORY_RECLAIM_KEEP env-=VICTORY_JOIN_PARTS env-=VICTORY_JOIN_BARRIERS env-=VICTORY_PORT_JOURNAL env-=VICTORY_LAND_SKIP env+=VICTORY_TEXTURE_MAX=384 env+=VICTORY_TEXTURE_BUDGET_MB=512 env-=VICTORY_MESH_POISON env-=VICTORY_DEBUG_BIG_TRIS env-=VICTORY_INPLACE_REFRESH_WAIT env-=VICTORY_BVH_MISS env-=VICTORY_PIPELINE_WAIT_MS env-=TU_MESH_CHUNK_NEST env-=TU_INDIRECT_CPU_PARAMS env-=TU_MESH_OVERLAP"
$A shell "[ -f $SET.base ] || cp $SET $SET.base"
$A push configs/settings_low_phone.xml /sdcard/victory/settings_low_phone.xml >/dev/null
while IFS='|' read -r -u 3 LABEL EDITS SETTINGS; do   # fd 3: adb/powershell inside the loop read stdin and swallowed the rest of the config (s32, s36)
  [ -z "$LABEL" ] && continue; case "$LABEL" in \#*) continue;; esac
  for r in $(seq 1 $RUNS); do
    bash scripts/stop.sh >/dev/null 2>&1
    $PY -I scripts/gn_container.py CUSTOM_GAME_1002 $BASE $RESETS $EDITS >/dev/null || { echo "env edit failed: $LABEL"; exit 1; }
    if [ "$SETTINGS" = "low" ]; then $A shell "cp /sdcard/victory/settings_low_phone.xml $SET"; else $A shell "cp $SET.base $SET"; fi
    echo "=== $LABEL run $r ($(date +%T)) edits: $EDITS settings: ${SETTINGS:-base}"
    bash scripts/experiment.sh "${LABEL}-r$r" "$EDITS settings=${SETTINGS:-base}" 2>&1 | grep -viE "deprec|getdata" | tail -2
  done
done 3< "$1"
bash scripts/stop.sh >/dev/null 2>&1
echo "series done $(date +%T)"
