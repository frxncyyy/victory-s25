#!/bin/bash
# Re-apply the runtime phone tuning lost on a reboot (15:22 reboot after stopping Samsung thermal + Qualcomm perf HAL).
# swap file 8 GB prio 5 before zram (-2), vm.swappiness 200, vm.watermark_scale_factor 300. lmkd tuning is pushed by launch.sh.
export MSYS_NO_PATHCONV=1
A="adb -s ${ADB_SERIAL:-192.168.178.132:5555}"
$A shell "su -c 'grep -q /data/swap/swapfile /proc/swaps || swapon -p 5 /data/swap/swapfile; echo 200 > /proc/sys/vm/swappiness; echo 300 > /proc/sys/vm/watermark_scale_factor; cat /proc/swaps; cat /proc/sys/vm/swappiness /proc/sys/vm/watermark_scale_factor'"
