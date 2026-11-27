#!/system/bin/sh
# Runs ON THE PHONE as root (one su): dmesg follow, events log follow, memory samples every 5 s.
# Output in /data/local/tmp/vmon/. Stop with: pkill -f phone_monitor.sh; pkill -f "dmesg -w"; pkill -f "logcat -b events"
D=/data/local/tmp/vmon; mkdir -p $D
dmesg -w > $D/dmesg.txt 2>&1 &
logcat -b events -v time > $D/events.txt 2>&1 &
echo "time,victory_pid,rss_kb,swap_kb,oom_adj,memavail_kb,swapfree_kb,psi_some_avg10,psi_full_avg10" > $D/mem.csv
while true; do
  P=$(pgrep -f 'victory.exe run' | head -1)
  if [ -n "$P" ]; then R=$(grep VmRSS /proc/$P/status | tr -s ' ' | cut -d' ' -f2); S=$(grep VmSwap /proc/$P/status | tr -s ' ' | cut -d' ' -f2); O=$(cat /proc/$P/oom_score_adj); else R=; S=; O=; fi
  M=$(grep MemAvailable /proc/meminfo | tr -s ' ' | cut -d' ' -f2); W=$(grep SwapFree /proc/meminfo | tr -s ' ' | cut -d' ' -f2)
  PS=$(grep some /proc/pressure/memory | sed 's/.*avg10=\([0-9.]*\).*/\1/'); PF=$(grep full /proc/pressure/memory | sed 's/.*avg10=\([0-9.]*\).*/\1/')
  echo "$(date +%T),$P,$R,$S,$O,$M,$W,$PS,$PF" >> $D/mem.csv
  sleep 5
done
