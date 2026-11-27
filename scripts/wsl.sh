#!/bin/bash
# Run a bash snippet file inside WSL Ubuntu (avoids quoting issues): wsl.sh <file.sh> [args]
F=$(wslpath "$(cygpath -w "$1" 2>/dev/null || echo "$1")" 2>/dev/null)
shift
MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -- bash "/mnt/c/Users/Pluto/Documents/ccc/${F#/mnt/c/Users/Pluto/Documents/ccc/}" "$@"
