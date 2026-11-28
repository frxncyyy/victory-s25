#!/bin/bash
# Wait until a series log says "series done", then stop everything, deploy an exe and start the next series.
# Usage: chain_next.sh <previous series log> <exe name> <series file> <new log>
cd "$(dirname "$0")/.."
until grep -q "series done" "$1" 2>/dev/null; do sleep 10; done
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/kill_runs.ps1
bash scripts/stop.sh >/dev/null 2>&1
bash scripts/deploy_exe.sh "$2" | tail -1
RUNS=${RUNS:-1} MEASURE_S=${MEASURE_S:-150} bash scripts/phaseb_series.sh "$3" > "$4" 2>&1
