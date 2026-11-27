#!/bin/bash
# Sample phone memory every N s into logs/mem_<ts>.csv: victory RSS/swap, MemAvailable, SwapFree, lmk kills, battery temp/level.
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"; N=${1:-10}; DUR=${2:-1800}
F="$(cd "$(dirname "$0")/.." && pwd)/logs/mem_$(date +%Y%m%d_%H%M%S).csv"
echo "time,victory_rss_mb,victory_swap_mb,memavail_mb,swapfree_mb,lmk_kills,batt_temp_c,batt_level" > "$F"; echo "$F"
END=$(( $(date +%s) + DUR ))
while [ $(date +%s) -lt $END ]; do
  L=$($A shell 'su -c "P=\$(pgrep -f victory.exe | head -1); [ -n \"\$P\" ] && grep -E \"^(VmRSS|VmSwap)\" /proc/\$P/status | tr -s \" \" | cut -d\" \" -f2 | tr \"\n\" \" \"; grep -E \"^(MemAvailable|SwapFree)\" /proc/meminfo | tr -s \" \" | cut -d\" \" -f2 | tr \"\n\" \" \"; logcat -d -s lowmemorykiller 2>/dev/null | grep -c \"Kill\|reaped\"; dumpsys battery | grep -E \"temperature|level\" | tr -s \" \" | cut -d\" \" -f3 | tr \"\n\" \" \""' 2>/dev/null | tr -d '\r')
  set -- $L
  if [ $# -ge 7 ]; then echo "$(date +%T),$(($1/1024)),$(($2/1024)),$(($3/1024)),$(($4/1024)),$5,$(awk "BEGIN{print $7/10}"),$6" >> "$F"; else echo "$(date +%T),,,,,,," >> "$F"; fi
  sleep $N
done
