# Samsung lmkd (slmk) tuning, run as root (idempotent).
# Verified by static analysis of /system/bin/lmkd (work/lmkd/, sha256 0f7c14d4…): "swap is low" is an OR of
#  A: SwapFree < SwapTotal*P/100 (P = ro.slmk.swap_free_low_percentage = 1, read at lmkd start; printed numbers);
#  D: PSI some avg10 >= 25 and SwapFree < SwapTotal*P2/100, P2 from check_origin_swap_free_low assuming a 4 GB swap
#     budget unless ro.slmk.base_swaptotal is set (→ "low" at ~4.2 GB used whatever the swap size): base 20480 → P2=1;
#  C/F: file cache <= 300/200 MB below the low watermark (no knob).
# sys.lmk.slmk_16up_* are written by lmkd only (never read). Changes take effect at lmkd start → ctl.restart
# (ActivityManager reconnects in ~1 s; never ctl.stop: AMS deadlocks).
P=persist.device_config.slmkd_native
[ "$(getprop $P.thrashing_limit)" = 2000 ] || setprop $P.thrashing_limit 2000
[ "$(getprop $P.thrashing_limit_critical)" = 3000 ] || setprop $P.thrashing_limit_critical 3000
[ "$(getprop $P.thrashing_limit_decay)" = 0 ] || setprop $P.thrashing_limit_decay 0
if [ "$(getprop ro.slmk.base_swaptotal)" != 20480 ]; then
  /data/adb/ksu/bin/resetprop ro.slmk.base_swaptotal 20480
  [ "$(getprop ro.slmk.swap_free_low_percentage)" = 1 ] || /data/adb/ksu/bin/resetprop ro.slmk.swap_free_low_percentage 1
  setprop ctl.restart lmkd; sleep 2; echo "lmkd restarted (base_swaptotal 20480)"
fi
setprop ctl.start lmkd
