#!/system/bin/sh
# Root, nohup: run the phone flat out (user 15:21: "remove the heat guard, I accept the risks").
# Every 2 s: GPU thermal_pwrlevel=0 (1200 MHz cap), GPU floor min_pwrlevel=$1 (0 = 1200 MHz always),
# CPU: Samsung cpufreq_limit/cpufreq_max_limit=-1 (SSRM had it at 2246400: perf 2.0 / prime 1.96-2.25 GHz).
# Rest: while no victory.exe runs, the stock limits are back (user 15:27: let it rest).
# Only safety: any cpu/gpu zone > 115 C (near the hardware trip: a thermal shutdown reboots the phone) -> give the
# limits back until all zones < 100 C, then resume. NEVER stop Samsung thermal / Qualcomm perf HAL services (D18: reboot).
# Stop: touch /data/local/tmp/unthrottle.stop   Log: /data/local/tmp/unthrottle.log
MINLVL=${1:-0}
K=/sys/class/kgsl/kgsl-3d0
CL=/sys/devices/system/cpu/cpufreq_limit/cpufreq_max_limit
S=/data/local/tmp/unthrottle.stop
L=/data/local/tmp/unthrottle.log
Z=""
for z in /sys/class/thermal/thermal_zone*; do
  n=$(cat $z/type)
  case "$n" in
    gpuss*) Z="$Z $z/temp" ;;
    cpu-*) Z="$Z $z/temp" ;;
  esac
done
rm -f $S
ORIG=$(cat $K/min_pwrlevel)
ORIGCL=$(cat $CL)
echo "$(date +%T) start v3 minlvl=$MINLVL orig_min=$ORIG orig_cpu_limit=$ORIGCL" >> $L
N=0
while [ ! -f $S ]; do
  H=$(cat $Z 2>/dev/null | sort -n | tail -1)
  if [ "$H" -gt 115000 ]; then
    echo "$(date +%T) NEAR-TRIP hot=$H -> limits back until < 100 C" >> $L
    echo $ORIG > $K/min_pwrlevel
    echo $ORIGCL > $CL
    while [ ! -f $S ] && [ "$(cat $Z 2>/dev/null | sort -n | tail -1)" -gt 100000 ]; do sleep 5; done
    echo "$(date +%T) resume" >> $L
    continue
  fi
  # Rest between runs (user 15:27): no game process -> normal limits, the phone cools at stock clocks.
  if ! ps -A | grep -q 'victory.exe'; then
    if [ "$(cat $K/min_pwrlevel)" != "$ORIG" ]; then echo $ORIG > $K/min_pwrlevel; echo $ORIGCL > $CL; echo "$(date +%T) rest (no game)" >> $L; fi
    sleep 5
    continue
  fi
  if [ "$(cat $K/thermal_pwrlevel)" != "0" ]; then echo 0 > $K/thermal_pwrlevel; fi
  if [ "$(cat $K/min_pwrlevel)" != "$MINLVL" ]; then echo $MINLVL > $K/min_pwrlevel; fi
  if [ "$(cat $CL)" != "-1" ]; then echo -1 > $CL; fi
  N=$((N+1))
  if [ $((N % 30)) -eq 0 ]; then echo "$(date +%T) hot=$H gpu=$(cat $K/gpuclk) cpu6max=$(cat /sys/devices/system/cpu/cpufreq/policy6/scaling_max_freq) batt=$(cat /sys/class/power_supply/battery/temp)" >> $L; fi
  # Samsung SSRM rewrites the CPU limit every ~5 s: put it back within 0.2 s.
  for t in 1 2 3 4 5 6 7 8 9 10; do
    if [ "$(cat $CL)" != "-1" ]; then echo -1 > $CL; fi
    sleep 0.2
  done
done
echo $ORIG > $K/min_pwrlevel
echo $ORIGCL > $CL
echo "$(date +%T) stopped, limits restored" >> $L
