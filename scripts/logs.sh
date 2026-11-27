#!/bin/bash
# Pull VIctory log (latest), vkd3d log, crashes, filtered logcat and meminfo into logs/run_<ts>/.
# Usage: logs.sh [label]
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
OUT="$(cd "$(dirname "$0")/.." && pwd)/logs/run_$(date +%Y%m%d_%H%M%S)${1:+_$1}"; mkdir -p "$OUT"; W=$(cygpath -w "$OUT")
L=$($A shell "cat /sdcard/victory/logs/latest.txt 2>/dev/null" | tr -d '\r' | tr '\\' '/' | xargs -r basename)
[ -n "$L" ] && $A pull "/sdcard/victory/logs/$L" "$W\victory.log" >/dev/null 2>&1
$A pull /sdcard/victory/logs/vkd3d.log "$W\vkd3d.log" >/dev/null 2>&1
$A shell "su -c 'cat /data/data/app.gamenative/CustomGames/victory/crashes.log 2>/dev/null; ls /sdcard/victory/data 2>/dev/null'" > "$OUT/misc.txt"
$A logcat -d > "$OUT/logcat_full.txt"
grep -iE "lowmemorykiller|lmkd|Killing|wine|victory|vkd3d|turnip|freedreno|kgsl|FATAL|crash|SIGSEGV|gamenative" "$OUT/logcat_full.txt" | grep -v FileUtils > "$OUT/logcat.txt"
$A shell "cat /proc/meminfo" > "$OUT/meminfo.txt"
$A shell dumpsys battery | grep -E "level|temperature" > "$OUT/battery.txt"
echo "$OUT"
echo "victory.log: $(wc -l < "$OUT/victory.log" 2>/dev/null) lines, vkd3d.log: $(wc -l < "$OUT/vkd3d.log" 2>/dev/null) lines, lmk lines: $(grep -ciE 'lowmemorykiller|lmkd.*kill' "$OUT/logcat_full.txt")"
