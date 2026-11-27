# Samsung lmkd (slmk) tuning, run as root (idempotent). Samsung reads persist.device_config.slmkd_native.*,
# not the AOSP lmkd_native names. With >16 GB swap ("16up" mode) it calls swap "low" once used swap passes
# 90% of persist.sys.zram.ram_expand_size (RAM Plus, stock 8192 MB = 7.5 GB) and every kill path
# (watermark / thrashing) requires "swap low"; it only computes this at lmkd start, so restart lmkd when it changes.
P=persist.device_config.slmkd_native
[ "$(getprop $P.thrashing_limit)" = 2000 ] || setprop $P.thrashing_limit 2000
[ "$(getprop $P.thrashing_limit_critical)" = 3000 ] || setprop $P.thrashing_limit_critical 3000
[ "$(getprop $P.thrashing_limit_decay)" = 0 ] || setprop $P.thrashing_limit_decay 0
if [ "$(getprop persist.sys.zram.ram_expand_size)" != 20480 ] || [ ! -f /dev/.lmkd_tuned ]; then
  setprop persist.sys.zram.ram_expand_size 20480
  setprop sys.lmk.slmk_16up_swap_used_threshold_kb 19922944
  setprop ctl.restart lmkd; sleep 2; touch /dev/.lmkd_tuned; echo "lmkd restarted"
fi
setprop ctl.start lmkd
