#!/bin/bash
# r19: r18 + memory agent switches (exe razda-dev f870a9a). Run ONLY while the app is stopped.
cd "$(dirname "$0")"; PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
"$PY" -I gn_container.py CUSTOM_GAME_1002 \
  env+=VICTORY_PRESSURE_AVAIL_MB=1024 env+=VICTORY_LIST_SHED_CALLS=1500 \
  env+=VICTORY_IDLE_LISTS=32 env+=VICTORY_LIST_IDLE_TRIM_S=2
# + Turnip p11 (patch 0007): free command-stream BOs over 1 MB on reset
"$PY" -I gn_container.py CUSTOM_GAME_1002 env+=TU_CS_KEEP_MAX_KB=1024
