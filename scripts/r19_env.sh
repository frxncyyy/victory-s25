#!/bin/bash
# r19: r18 + memory agent switches (exe razda-dev f870a9a). Run ONLY while the app is stopped.
cd "$(dirname "$0")"
py -I gn_container.py CUSTOM_GAME_1002 \
  env+=VICTORY_PRESSURE_AVAIL_MB=1024 env+=VICTORY_LIST_SHED_CALLS=1500 \
  env+=VICTORY_IDLE_LISTS=32 env+=VICTORY_LIST_IDLE_TRIM_S=2
