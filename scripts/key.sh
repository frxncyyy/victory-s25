#!/bin/bash
# Press keys in the running game through VICTORY_KEY_FILE (H:\keys.txt = /sdcard/victory/keys.txt).
# Usage: key.sh <key>[:hold_ms] [<key>[:hold_ms] ...]   (one press per ~0.8 s). Keys: Enter Esc Tab Back Up Down Left Right A-Z 0-9
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
for k in "$@"; do key=${k%%:*}; hold=200; [[ $k == *:* ]] && hold=${k##*:}; $A shell "echo '$key $hold' > /sdcard/victory/keys.txt"; sleep $(awk "BEGIN{print ($hold/1000)+0.7}"); done
