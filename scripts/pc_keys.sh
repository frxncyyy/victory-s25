#!/bin/bash
# PC: press keys in the running PC title through VICTORY_KEY_FILE (work/pc_keys.txt), same syntax as key.sh.
# Usage: pc_keys.sh <key>[:hold_ms] ...     |   pc_keys.sh --hold-enter  (holds A until work/pc_keys.stop exists)
F=/c/Users/Pluto/Documents/work/pc_keys.txt
if [ "$1" = "--hold-enter" ]; then rm -f ${F%.txt}.stop; while [ ! -f ${F%.txt}.stop ]; do echo "Enter 20000" > $F; sleep 19.5; done; exit 0; fi
for k in "$@"; do key=${k%%:*}; hold=200; [[ $k == *:* ]] && hold=${k##*:}; echo "$key $hold" > $F; sleep $(awk "BEGIN{print ($hold/1000)+0.3}"); done
