#!/bin/bash
# Install an adrenotools Turnip build (dir with libvulkan_freedreno.so + meta.json) into GameNative as
# contents/adrenotools/<name>/ and select it for container 1002 (gfx.version=<name>).
# Usage: deploy_driver.sh <local_dir> <name>     Revert: gfx.version=BannersA8xx-r3; rm -r that dir.
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
SRC=$1; NAME=$2
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
D=/data/data/app.gamenative/files/contents/adrenotools/$NAME
CTX=u:object_r:app_data_file:s0:c156,c257,c512,c768
$A shell "mkdir -p /sdcard/victory/tmp/$NAME"
for f in libvulkan_freedreno.so meta.json; do $A push "$(cygpath -w "$SRC/$f")" /sdcard/victory/tmp/$NAME/$f >/dev/null; done
$A shell "su -c 'mkdir -p $D; cp /sdcard/victory/tmp/$NAME/* $D/; sed s#BannersA8xx-r3#$NAME#g /data/data/app.gamenative/files/contents/adrenotools/BannersA8xx-r3/icd.json > $D/icd.json 2>/dev/null; chown -R 10412:10412 $D; chmod 755 $D; chmod 644 $D/*; chcon -R $CTX $D; ls -la $D; sha256sum $D/libvulkan_freedreno.so'"
/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe -I scripts/gn_container.py CUSTOM_GAME_1002 gfx.version=$NAME | tr ',' '\n' | grep "^version="
