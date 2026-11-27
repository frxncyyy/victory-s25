#!/bin/bash
# Find code referencing an address (RIP-relative comment) in a title image; prints 30 lines before each hit.
# Usage: xref.sh <image> <hexaddr-without-0x> > out
O=$(ls -d ~/llvm-mingw-*/bin)/llvm-objdump
$O -d --no-show-raw-insn "$1" | awk -v pat="# 0x$2" '{buf[NR%40]=$0} index($0,pat){print "=====";for(i=NR-30;i<=NR;i++) if(i>0) print buf[i%40]}'
