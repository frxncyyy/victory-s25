#!/bin/bash
# r18: r17 memory cuts + speed switches (speed agent). Run ONLY while the app is stopped.
cd "$(dirname "$0")"
py -I gn_container.py CUSTOM_GAME_1002 \
  env+=VICTORY_PORT_GUARD=1 env+=VICTORY_GUARD_HOT=1500 env+=VICTORY_GUARD_HOT_SLACK_MS=200 \
  env+=VICTORY_WATCH_REST=100 env+=VICTORY_LAND_THREADS=4
