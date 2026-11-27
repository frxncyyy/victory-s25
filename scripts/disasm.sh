#!/bin/bash
# Disassemble a VIctory-patched title image around RVAs (run in WSL). Also prints strings that
# RIP-relative LEAs in the window point at.  Usage: disasm.sh <image.dll> <rva> [rva...]
O=$(ls -d ~/llvm-mingw-*/bin)/llvm-objdump
F=$1; shift
IB=$($O -p "$F" | awk '/^ImageBase/{print $2}'); IB=$((16#${IB}))
for rva in "$@"; do
  s=$(printf "0x%x" $((IB + rva - 0x80))); e=$(printf "0x%x" $((IB + rva + 0x10)))
  echo "== rva $rva"
  $O -d --no-show-raw-insn --start-address=$s --stop-address=$e "$F" | tail -n +7 | cut -c1-120 > /tmp/dis.txt
  cat /tmp/dis.txt
  for a in $(grep -oE "# 0x[0-9a-f]+" /tmp/dis.txt | cut -c3-); do
    off=$((a - IB))
    str=$($O -s --start-address=$a --stop-address=$((a+96)) "$F" 2>/dev/null | tail -n +5 | awk '{print $NF}' | tr -d '\n' | cut -c1-90)
    echo "   [$a rva $(printf 0x%x $off)] $str"
  done
done
