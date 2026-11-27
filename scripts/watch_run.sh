#!/bin/bash
# Watch a running VIctory session. Every I s: alive?, RSS/swap of victory.exe, MemAvailable, last frame, Mesa errors,
# a phone screenshot (logs/watch_<ts>/NNN.png). Exits as soon as victory.exe is gone. On the phone it also snapshots
# /proc/<pid>/maps of victory.exe every second (for symbolizing driver crashes): /sdcard/victory/logs/maps.txt
# Usage: watch_run.sh [seconds_total=600] [interval=10]
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
T=${1:-600}; I=${2:-10}; t=0; n=0
O=logs/watch_$(date +%Y%m%d_%H%M%S); mkdir -p $O
cat > /tmp/mapsnap.sh <<'EOF'
#!/system/bin/sh
# keep a copy of victory.exe's maps (last one survives its death); stop after 30 min
i=0; while [ $i -lt 1800 ]; do
  P=$(ps -A -o PID,ARGS | grep 'victory.exe run' | grep -v grep | awk '{print $1}' | head -1)
  [ -n "$P" ] && cat /proc/$P/maps > /sdcard/victory/logs/maps.tmp 2>/dev/null && mv /sdcard/victory/logs/maps.tmp /sdcard/victory/logs/maps.txt
  sleep 1; i=$((i+1)); done
EOF
$A push "$(cygpath -w /tmp/mapsnap.sh)" /data/local/tmp/mapsnap.sh >/dev/null
$A shell "su -c 'pkill -f mapsnap.sh; setsid sh /data/local/tmp/mapsnap.sh </dev/null >/dev/null 2>&1 &'"
while [ $t -le $T ]; do
  L=$($A shell "su -c '
    P=\$(ps -A -o PID,ARGS | grep \"victory.exe run\" | grep -v grep | awk \"{print \\\$1}\" | head -1)
    M=\$(grep MemAvailable /proc/meminfo | awk \"{print int(\\\$2/1024)}\")
    G=\$(grep KgslShmemUsage /proc/meminfo | awk \"{print int(\\\$2/1024)}\")
    LG=\$(ls -t /sdcard/victory/logs/victory-*.log | head -1)
    F=\$(grep -a -oE \"frame=[0-9]+\" \$LG | tail -1)
    E=\$(grep -a -c \"TU: \" /sdcard/victory/logs/mesa.log 2>/dev/null)
    X=\$(grep -a -c \"exited with\" \$LG)
    if [ -n \"\$P\" ]; then R=\$(grep VmRSS /proc/\$P/status | awk \"{print int(\\\$2/1024)}\"); S=\$(grep VmSwap /proc/\$P/status | awk \"{print int(\\\$2/1024)}\"); fi
    echo \"pid=\${P:-DEAD} rss=\${R:-0}MB swap=\${S:-0}MB avail=\${M}MB gpu=\${G}MB \$F mesaTU=\$E exited=\$X\"'" | tr -d '\r')
  n=$((n+1)); f=$(printf "%s/%03d.png" $O $n); $A exec-out screencap -p > $f 2>/dev/null
  echo "$(date +%T) $L shot=$f"
  case "$L" in *pid=DEAD*|*exited=1*) echo "victory gone"; break;; esac
  sleep $I; t=$((t+I))
done
echo "out: $O"
