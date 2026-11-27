#!/bin/bash
# Diagnostic win64 build of our vkd3d-proton (victory-s25) with breadcrumbs/trace compiled in (-Denable_trace=true),
# for finding which command loses the device (VKD3D_CONFIG=breadcrumbs). Run build_vkd3d.sh x86_64 first (cross file).
# Usage (WSL): bash build_vkd3d_trace.sh   Output: ~/vkd3d-out/x86_64-trace/d3d12.dll, d3d12core.dll
set -e
cd ~/vkd3d-proton
rm -rf build-x86_64-trace
meson setup build-x86_64-trace --cross-file cross-x86_64.txt --buildtype release -Denable_tests=false -Denable_extras=false -Denable_trace=true > /tmp/meson-trace.log 2>&1 || { tail -20 /tmp/meson-trace.log; exit 1; }
ninja -C build-x86_64-trace > /tmp/ninja-trace.log 2>&1 || { grep -A12 FAILED /tmp/ninja-trace.log | head -40; exit 1; }
mkdir -p ~/vkd3d-out/x86_64-trace
find build-x86_64-trace -name 'd3d12*.dll' -exec cp {} ~/vkd3d-out/x86_64-trace/ \;
ls -la ~/vkd3d-out/x86_64-trace; git log -1 --format='vkd3d-proton %H (trace build)'
