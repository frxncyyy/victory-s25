#!/bin/bash
# Deploy a vkd3d-proton build into GameNative's VKD3D content profile (contents/VKD3D/<profile>), which the app
# re-extracts into the container prefix at every launch. 64-bit DLLs -> system32, i686 -> syswow64.
# Usage: deploy_vkd3d.sh <x86_64|arm64ec> [PROFILE_DIR=3.1-1]
export MSYS_NO_PATHCONV=1
ARCH=${1:-x86_64}; PROF=${2:-3.1-1}; OUT=${VKD3D_OUT:-'~/vkd3d-out'}   # VKD3D_OUT=~/vkd3d-out-opt for the opt build (0004+0005)
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
CTX=u:object_r:app_data_file:s0:c156,c257,c512,c768
STAGE='C:\Users\Pluto\Documents\ccc\logs\vkd3d_stage'
wsl -d Ubuntu-24.04 -- bash -c "rm -rf /mnt/c/Users/Pluto/Documents/ccc/logs/vkd3d_stage && mkdir -p /mnt/c/Users/Pluto/Documents/ccc/logs/vkd3d_stage/system32 /mnt/c/Users/Pluto/Documents/ccc/logs/vkd3d_stage/syswow64 && cp $OUT/$ARCH/d3d12*.dll /mnt/c/Users/Pluto/Documents/ccc/logs/vkd3d_stage/system32/ && cp ~/vkd3d-out/i686/d3d12*.dll /mnt/c/Users/Pluto/Documents/ccc/logs/vkd3d_stage/syswow64/" || exit 1
$A shell "rm -rf /data/local/tmp/vkd3d_stage"
$A push "$STAGE" /data/local/tmp/vkd3d_stage >/dev/null
D=/data/data/app.gamenative/files/contents/VKD3D/$PROF
$A shell "su -c 'for d in system32 syswow64; do for f in d3d12.dll d3d12core.dll; do cat /data/local/tmp/vkd3d_stage/\$d/\$f > $D/\$d/\$f; chown 10412:10412 $D/\$d/\$f; chcon $CTX $D/\$d/\$f; done; done; md5sum $D/system32/*.dll $D/syswow64/*.dll'"
