#!/bin/bash
# Launch the D3D12 probe (custom game 1001) through GameNative via intent, wait, collect results.
# Output: logs/probe_<ts>/{d3d12probe.txt,vkd3d.log,logcat.txt,screen.png}
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
TS=$(date +%Y%m%d_%H%M%S); OUT="$(dirname "$0")/../logs/probe_$TS"; mkdir -p "$OUT"
G=/data/data/app.gamenative/CustomGames/d3d12probe
PFX=/data/data/app.gamenative/files/imagefs_shared/home/xuser-CUSTOM_GAME_1001/.wine/drive_c
$A shell "su -c 'rm -f $G/d3d12probe.txt $PFX/vkd3d.log'"
$A shell am force-stop app.gamenative; sleep 1
$A logcat -c
$A shell am start -a app.gamenative.LAUNCH_GAME -n app.gamenative/.MainActivity --ei app_id 1001 --es game_source CUSTOM_GAME >/dev/null
for i in $(seq 1 ${WAIT:-12}); do sleep 5; $A shell "su -c 'test -s $G/d3d12probe.txt && grep -q RESULT\|FAIL $G/d3d12probe.txt'" && break; done
sleep 2
$A exec-out screencap -p > "$OUT/screen.png"
$A shell "su -c 'cat $G/d3d12probe.txt'" > "$OUT/d3d12probe.txt" 2>&1
$A shell "su -c 'cat $PFX/vkd3d.log'" > "$OUT/vkd3d.log" 2>&1
$A logcat -d > "$OUT/logcat.txt"
echo "== $OUT"; cat "$OUT/d3d12probe.txt"
echo "== vkd3d.log: $(wc -l < "$OUT/vkd3d.log") lines"; grep -iE "err|warn|mesh|shader model|feature level|Vulkan|driver" "$OUT/vkd3d.log" | head -${VLINES:-25}
