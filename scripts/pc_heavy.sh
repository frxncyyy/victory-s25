#!/bin/bash
# Run a heavy PC job (cargo build, shader translation, WSL build) only if scripts/pc_guard.ps1 allows it, at low
# priority with at most 2 parallel jobs where the tool supports it. Why: the PC hung on 2026-11-28 00:44 (memory
# exhausted by leaked GPU-driver memory plus heavy jobs). Usage: pc_heavy.sh <command...>
G="$(cd "$(dirname "$0")" && pwd)/pc_guard.ps1"   # runs the command in the caller's directory
powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$G")" || { echo "pc_heavy: refused by pc_guard"; exit 1; }
export CARGO_BUILD_JOBS=2
exec nice -n 10 "$@"
