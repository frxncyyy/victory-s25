#!/bin/bash
# Disassemble an absolute VA range of a title image (WSL). Usage: dis_range.sh <image> <start_va> <end_va>
O=$(ls -d ~/llvm-mingw-*/bin)/llvm-objdump
$O -d --no-show-raw-insn --start-address=$2 --stop-address=$3 "$1" | tail -n +7 | cut -c1-120
