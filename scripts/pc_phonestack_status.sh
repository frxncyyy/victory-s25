#!/bin/bash
# One-line status of a pc_phonestack run (latest by default): last fps line (draws, dropped), memory sample, captures.
# Usage: pc_phonestack_status.sh [run_dir]
R=${1:-$(ls -d /c/Users/Pluto/Documents/work/phonestack/runs/*/ | tail -1)}
sed 's/\x1b\[[0-9;]*m//g' "$R/victory.err" | grep " fps, " | tail -1 | sed -E 's/.*INFO victory_gpu::host: //' | cut -c1-260
tail -1 "$R/mem.csv"; ls "$R/cap" | grep -v ops | tr '\n' ' '; echo
