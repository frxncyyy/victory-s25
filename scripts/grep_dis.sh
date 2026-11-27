#!/bin/bash
# grep the full disassembly of a title image with an extended regex, 12 lines of context before. Usage: grep_dis.sh <image> <regex>
O=$(ls -d ~/llvm-mingw-*/bin)/llvm-objdump
$O -d --no-show-raw-insn "$1" | awk -v re="$2" '{buf[NR%16]=$0} $0 ~ re {print "=====";for(i=NR-12;i<=NR;i++) if(i>0) print buf[i%16]}'
