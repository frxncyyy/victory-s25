#!/system/bin/sh
# Root, nohup: keep the GPU thermal cap lifted while safe (user 12:30 allowed removing throttling). GPU only: CPU sensors
# reach 105 C under this load (12:32), the CPU caps stay. Every 2 s: thermal_pwrlevel=0 (1.2 GHz cap), min_pwrlevel=$1.
# Guard: battery > 44.0 C, gpu zone > 95 C or cpu zone > 110 C -> release (restore floor), pause until battery < 40 C, resume.
# Stop: touch /data/local/tmp/unthrottle.stop   Log: /data/local/tmp/unthrottle.log
MINLVL=${1:-5}
K=/sys/class/kgsl/kgsl-3d0
S=/data/local/tmp/unthrottle.stop
L=/data/local/tmp/unthrottle.log
GZ=""
CZ=""
for z in /sys/class/thermal/thermal_zone*; do
  n=$(cat $z/type)
  case "$n" in
    gpuss*) GZ="$GZ $z/temp" ;;
    cpu-*) CZ="$CZ $z/temp" ;;
  esac
done
rm -f $S
ORIG=$(cat $K/min_pwrlevel)
echo "$(date +%T) start minlvl=$MINLVL orig_min=$ORIG" >> $L
N=0
while [ ! -f $S ]; do
  B=$(cat /sys/class/power_supply/battery/temp)
  G=$(cat $GZ | sort -n | tail -1)
  H=$(cat $CZ | sort -n | tail -1)
  if [ "$B" -gt 440 ] || [ "$G" -gt 95000 ] || [ "$H" -gt 110000 ]; then
    echo "$(date +%T) GUARD batt=$B gpuT=$G cpuT=$H release (pause until batt < 40.0 C)" >> $L
    echo $ORIG > $K/min_pwrlevel
    while [ ! -f $S ] && [ "$(cat /sys/class/power_supply/battery/temp)" -gt 400 ]; do sleep 10; done
    echo "$(date +%T) resume batt=$(cat /sys/class/power_supply/battery/temp)" >> $L
    continue
  fi
  if [ "$(cat $K/thermal_pwrlevel)" != "0" ]; then echo 0 > $K/thermal_pwrlevel; fi
  if [ "$(cat $K/min_pwrlevel)" != "$MINLVL" ]; then echo $MINLVL > $K/min_pwrlevel; fi
  N=$((N+1))
  if [ $((N % 30)) -eq 0 ]; then echo "$(date +%T) batt=$B gpuT=$G cpuT=$H clk=$(cat $K/gpuclk)" >> $L; fi
  sleep 2
done
echo $ORIG > $K/min_pwrlevel
echo "$(date +%T) stopped, min_pwrlevel restored $ORIG" >> $L
