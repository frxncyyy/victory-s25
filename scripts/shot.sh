#!/bin/bash
# Phone screenshot into evidence/ (or logs/ with --tmp). Usage: shot.sh <name> [--tmp]
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$ROOT/evidence"; [ "$2" = "--tmp" ] && DIR="$ROOT/logs"
mkdir -p "$DIR"; F="$DIR/$(date +%Y%m%d_%H%M%S)_${1:-shot}.png"
$A exec-out screencap -p > "$F" && echo "$F"
