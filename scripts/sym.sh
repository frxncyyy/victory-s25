#!/bin/bash
# Symbolize victory.exe RVAs with llvm-symbolizer + PDB (WSL). Usage: sym.sh <victory.exe> <rva>...
S=$(ls -d ~/llvm-mingw-*/bin)/llvm-symbolizer
EXE=$1; shift
for r in "$@"; do printf "%s: " $r; $S --obj="$EXE" --adjust-vma=0 $(printf "0x%x" $((0x140000000 + r))) | head -2 | tr '\n' ' '; echo; done
