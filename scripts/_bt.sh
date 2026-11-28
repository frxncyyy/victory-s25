rm -f ~/banners-a8xx/ourpatches/*.patch
P=/mnt/c/Users/Pluto/Documents/ccc/patches/turnip
bash /mnt/c/Users/Pluto/Documents/ccc/scripts/build_turnip.sh $P/0001-*.patch $P/0002-*.patch $P/0003-*.patch $P/0004-*.patch $P/0005-*.patch $P/0006-*.patch
grep -c "TU_KGSL_ADDR_RO" /root/banners-a8xx/turnip_workdir/mesa/src/freedreno/vulkan/tu_knl_kgsl.cc
