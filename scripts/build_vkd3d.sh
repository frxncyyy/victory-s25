#!/bin/bash
# Build patched vkd3d-proton (victory-s25 branch) for x86_64 and arm64ec with llvm-mingw, in WSL Ubuntu 24.04.
# Prereqs: apt install meson ninja-build glslang-tools git python3; llvm-mingw 20261117 in ~/llvm-mingw-*.
# Usage: bash build_vkd3d.sh [x86_64|arm64ec|i686 ...]   Output: ~/vkd3d-out/<arch>/d3d12.dll, d3d12core.dll
set -e
L=$(ls -d ~/llvm-mingw-20261117-ucrt-ubuntu-22.04-x86_64)/bin
SRC=~/vkd3d-proton
ARCHES=${*:-x86_64 arm64ec i686}
cd "$SRC"
for A in $ARCHES; do
  case $A in
    arm64ec) FAM=aarch64; CPU=aarch64 ;;
    i686)    FAM=x86;     CPU=i686 ;;
    *)       FAM=x86_64;  CPU=x86_64 ;;
  esac
  CF=cross-$A.txt
  cat > "$CF" <<EOF
[binaries]
c = '$L/$A-w64-mingw32-clang'
cpp = '$L/$A-w64-mingw32-clang++'
ar = '$L/llvm-ar'
strip = '$L/llvm-strip'
windres = '$L/$A-w64-mingw32-windres'
widl = '$L/$A-w64-mingw32-widl'
[built-in options]
c_link_args = ['-static']
cpp_link_args = ['-static']
[properties]
needs_exe_wrapper = true
[host_machine]
system = 'windows'
cpu_family = '$FAM'
cpu = '$CPU'
endian = 'little'
EOF
  rm -rf build-$A
  meson setup build-$A --cross-file "$CF" --buildtype release -Denable_tests=false -Denable_extras=false > /tmp/meson-$A.log 2>&1 || { echo "meson $A failed"; tail -20 /tmp/meson-$A.log; exit 1; }
  ninja -C build-$A > /tmp/ninja-$A.log 2>&1 || { echo "ninja $A failed"; grep -A12 FAILED /tmp/ninja-$A.log | head -40; exit 1; }
  mkdir -p ~/vkd3d-out/$A
  find build-$A -name 'd3d12*.dll' -exec cp {} ~/vkd3d-out/$A/ \;
  echo "built $A: $(ls ~/vkd3d-out/$A)"
done
git -C "$SRC" log -1 --format='vkd3d-proton %H %s'
