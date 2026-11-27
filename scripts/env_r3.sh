#!/bin/bash
# Container 1002 env for run r3 (apply ONLY with GameNative stopped: the app rewrites the container on exit).
# Aligns the phone with the PC base settings that rendered the prologue correctly (scripts/pc_run.ps1 $base, -Phone
# texture profile): ambient light for the missing ray-traced bounce light, no wait on title remaps, relay/batching.
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
$PY -I scripts/gn_container.py CUSTOM_GAME_1002 \
  env+=VICTORY_AMBIENT=0.8 env+=VICTORY_TEXTURE_NO_WAIT=1 env+=VICTORY_RELAY=2 env+=VICTORY_WIDE_BACK=1 \
  env+=VICTORY_CARD_REHASH_RUNS=1 env+=VICTORY_JOIN_COPIES=1 env+=VICTORY_INDIRECT_WINDOW=1 env+=VICTORY_RELAY_COPY=1 \
  env+=VICTORY_CARD_STEPS=2 env+=VICTORY_INDIRECT_BATCH=2 env+=VICTORY_MAP_THREADS=1 env+=VICTORY_TITLE_PRIORITIES=0 \
  env+=VICTORY_SHOW_AFTER=1 env+=VICTORY_TEXTURE_MAX=512 env+=VICTORY_TEXTURE_BUDGET_MB=1024 \
  env+=TU_MAX_SHADER_INSTRS=250000 | tr ' ' '\n' | grep -cE "^(VICTORY|TU_)"
