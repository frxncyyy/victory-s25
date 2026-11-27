#!/bin/bash
# One bring-up trial: set VICTORY_* env (replacing all VICTORY_*), launch, wait, report survival + screenshot.
# Usage: trial.sh <label> <seconds> [VAR=VAL ...]   (always keeps HOST_VIEWS/RAW_VIEWS/KEY_FILE/CARD_AWAKE)
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
LABEL=$1; SECS=$2; shift 2
PY=/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe
ARGS=(env-prefix=VICTORY_ env+=VICTORY_HOST_VIEWS=1000000 env+=VICTORY_RAW_VIEWS=0 env+=VICTORY_KEY_FILE=H:/keys.txt env+=VICTORY_CARD_AWAKE=0)
for kv in "$@"; do ARGS+=("env+=$kv"); done
$PY -I scripts/gn_container.py CUSTOM_GAME_1002 "${ARGS[@]}" | head -1 | tr ' ' '\n' | grep -E "^(VICTORY|EVSHIM|VKD3D|TU_)" | tr '\n' ' '; echo
bash scripts/launch.sh >/dev/null
sleep "$SECS"
SHOT=$(bash scripts/shot.sh "$LABEL" --tmp)
OUT=$(bash scripts/logs.sh "$LABEL" 2>/dev/null | head -1)
V="$OUT/victory.log"
echo "trial $LABEL: frames=$(grep -c 'frame presented' "$V") last=$(sed 's/\x1b\[[0-9;]*m//g' "$V" | grep 'frame presented' | tail -1 | grep -oE 'frame=[0-9]+') exit=$(grep -oE 'exited with 0x[0-9a-f]+' "$V" | tail -1) exc=$(grep -oE 'unhandled exception 0x[0-9a-f]+ at [^ ]+' "$V" | head -1)"
echo "shot $SHOT"; echo "log $V"
