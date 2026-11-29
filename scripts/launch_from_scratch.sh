#!/bin/bash
# From-scratch, idempotent setup + launch of the KEPT config A4p (STATUS D123: 370 ms/frame mean of 2 runs)
# on a phone that has GameNative 1.4.1 installed and the custom-game container CUSTOM_GAME_1002 created
# (VIctory as the custom game, title files on its G: drive, VKD3D 3.1 content profile and the BannersA8xx-r3
# adrenotools driver imported in GameNative once by hand). Every step can be re-run: it checks before it changes.
#
# Usage: bash scripts/launch_from_scratch.sh
#   MODE=launch  (default) set up, then launch + press A past the account picker + screenshot watch (run_prologue.sh)
#   MODE=measure set up, then one measured run exactly as the series do (experiment.sh -> logs/experiments.csv)
#   MODE=setup   set up only, app left stopped
#   DRIVER_NAME=TurnipVS25p25  DRIVER_DIR=<dir with libvulkan_freedreno.so + meta.json>   kept driver (parameter)
#   EXE=victory-all4.exe       built exe in work/razda-dev/target/diag (A4p: md5 5101e5b3)
#   VKD3D_OUT=~/vkd3d-out-opt2 WSL dir of the vkd3d-proton build (opt2 = 3.1 + 0004/0005/0006)
#   WARM=auto|0                warm the pipeline store when a pipeline book exists but was never warmed (auto)
# Needs: adb over Wi-Fi to the phone (ADB_SERIAL), root (su) on the phone, WSL Ubuntu-24.04 with the vkd3d build,
# Windows Python (PY). No secrets are used or stored.
set -u
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1
export ADB_SERIAL=${ADB_SERIAL:-192.168.178.132:5555}
A="adb -s $ADB_SERIAL"
PY=${PY:-/c/Users/Pluto/AppData/Local/Programs/Python/Python312/python.exe}
MODE=${MODE:-launch}
DRIVER_NAME=${DRIVER_NAME:-TurnipVS25p25}
DRIVER_DIR=${DRIVER_DIR:-C:/Users/Pluto/Documents/work/turnip/$DRIVER_NAME}
EXE=${EXE:-victory-all4.exe}
export VKD3D_OUT=${VKD3D_OUT:-'~/vkd3d-out-opt2'}
WARM=${WARM:-auto}
CID=CUSTOM_GAME_1002
CONFIG_FILE=configs/phaseb_series54.txt; CONFIG_LABEL=A4p-r2        # the exact A4p line (D123 run r2c used it)
GN=/data/data/app.gamenative
HOME_DIR=$GN/files/imagefs_shared/home/xuser-$CID                   # container dir (.container JSON, .wine prefix)
SET=/sdcard/victory/data/7952987A/storage/settings/settings.xml      # the title's RAGE settings.xml
STORE=/sdcard/victory/cache-razda-ih3                                # = VICTORY_CACHE_DIR H:\cache-razda-ih3 (H: = /sdcard/victory)
die() { echo "ERROR: $*"; exit 1; }
step() { echo; echo "=== $*"; }

step "0. checks: adb, root, GameNative, container"
[ "$($A get-state 2>/dev/null)" = device ] || die "phone not reachable on $ADB_SERIAL (adb connect first)"
[ "$($A shell "su -c id -u" | tr -d '\r')" = 0 ] || die "no root (su) on the phone"
$A shell pm path app.gamenative >/dev/null || die "GameNative (app.gamenative) not installed"
echo "GameNative $($A shell "dumpsys package app.gamenative | grep -m1 versionName" | tr -d '\r ') (tested with 1.4.1)"
$A shell "su -c 'test -f $HOME_DIR/.container'" || die "container $CID missing: create the custom game in GameNative first"
$A shell "su -c 'test -d $GN/files/contents/VKD3D/3.1-1/system32'" || die "VKD3D 3.1-1 content profile missing (install VKD3D 3.1 in GameNative)"
$A shell "su -c 'test -f $GN/files/contents/adrenotools/BannersA8xx-r3/icd.json'" || die "adrenotools BannersA8xx-r3 missing (deploy_driver.sh copies its icd.json)"
[ -f "$DRIVER_DIR/libvulkan_freedreno.so" ] || die "driver build not found: $DRIVER_DIR"
[ -f "C:/Users/Pluto/Documents/work/razda-dev/target/diag/$EXE" ] || die "exe not found: $EXE"
grep -q "^$CONFIG_LABEL|" $CONFIG_FILE || die "$CONFIG_LABEL not in $CONFIG_FILE"

step "1. phone tuning (lost at every reboot): swap file, swappiness, watermark, vm.max_map_count"
# An 8 GB swap file at priority 5 (before zram's -2); created once if missing and there is room (>= 12 GB free).
if ! $A shell "su -c 'test -f /data/swap/swapfile'"; then
  FREE_KB=$($A shell "df -k /data | tail -1" | awk '{print $4}')
  if [ "${FREE_KB:-0}" -ge 12582912 ]; then
    $A shell "su -c 'mkdir -p /data/swap && dd if=/dev/zero of=/data/swap/swapfile bs=1048576 count=8192 && chmod 600 /data/swap/swapfile && mkswap /data/swap/swapfile'" \
      || die "swap file creation failed"
  else
    echo "WARNING: less than 12 GB free on /data: no swap file (expect lmkd kills in the world)"
  fi
fi
# vm.max_map_count 1048576 (65530 after a reboot = mmap failures inside Wine+FEX, D23), swapon, swappiness 200,
# watermark_scale_factor 300 (scripts/phone_after_reboot.sh, already idempotent).
bash scripts/phone_after_reboot.sh

step "2. lmkd tuning (Samsung slmk thresholds; restarted only when they change)"
$A push scripts/phone_lmkd_tune.sh /data/local/tmp/lmkd_tune.sh >/dev/null && $A shell "su -c 'sh /data/local/tmp/lmkd_tune.sh'"

step "3. app stopped (deploys need it; kills leftover uid-10412 processes too)"
bash scripts/stop.sh

step "4. vkd3d-proton opt2 (3.1 + 0004 small buffers, 0005 UAV no clear src, 0006 keep render pass) -> VKD3D/3.1-1"
# GameNative re-extracts the content profile into the prefix at every launch, so the profile is what counts.
bash scripts/deploy_vkd3d.sh arm64ec 3.1-1 || die "vkd3d deploy failed"

step "5. Turnip $DRIVER_NAME -> contents/adrenotools/$DRIVER_NAME, selected as gfx.version"
bash scripts/deploy_driver.sh "$DRIVER_DIR" "$DRIVER_NAME" || die "driver deploy failed"

step "6. exe $EXE -> CustomGames/victory/victory.exe (skipped when the md5 already matches)"
WANT=$(md5sum "C:/Users/Pluto/Documents/work/razda-dev/target/diag/$EXE" | cut -c1-32)
HAVE=$($A shell "su -c 'md5sum $GN/CustomGames/victory/victory.exe 2>/dev/null'" | cut -c1-32)
if [ "$WANT" != "$HAVE" ]; then bash scripts/deploy_exe.sh "$EXE" || die "exe deploy failed"; else echo "victory.exe already $WANT"; fi

step "7. title settings: configs/settings_low_phone.xml (the original kept once as settings.xml.base)"
if $A shell "test -d $(dirname $SET)"; then
  $A push configs/settings_low_phone.xml /sdcard/victory/settings_low_phone.xml >/dev/null
  $A shell "[ -f $SET ] && [ ! -f $SET.base ] && cp $SET $SET.base; cp /sdcard/victory/settings_low_phone.xml $SET"
else
  echo "WARNING: $(dirname $SET) does not exist yet: start the title once (it writes its settings), then re-run this script"
fi

step "8. container: audio, D3D overrides, command line, then the A4p env exactly as phaseb_series.sh builds it"
# ALSA audio (D9/D21: with PulseAudio the title's audio stream never drains -> assert at title+0x4dcbc9d after ~25 s).
# GameNative writes the audio driver into the prefix registry only when the container is created: check it.
$A shell "su -c 'grep -q Audio.=.alsa $HOME_DIR/.wine/user.reg'" \
  || echo "WARNING: prefix registry has no \"Audio\"=\"alsa\" (container created with another audio driver? D21)"
# D3D DLL overrides (D22: GameNative does not write them; without them wined3d/builtin d3d12 is used) and the
# normal run command line (after_warm.sh sets the same).
$PY -I scripts/gn_container.py $CID audioDriver=alsa \
  'env+=WINEDLLOVERRIDES=d3dcompiler_47=n,b;d3d12=n;d3d12core=n;dxgi=n;d3d11=n;d3d10core=n;d3d9=n' \
  'execArgs=run G:\game_scarlett_master.exe --execute --console series-s' >/dev/null || die "container edit failed"
# The A4p env = BASE, then RESETS, then the line's edits, applied in that order to the container's current env
# (scripts/phaseb_series.sh, read here, not run): BASE is the Phase A base; RESETS removes (env-=) or sets back
# (env+=) every switch an earlier series line may have left in the container, and sets fexcorePreset=COMPATIBILITY;
# the A4p line then sets its own values (later edits win). Variables in none of the three lists stay as they are.
eval "$(grep -E '^(BASE|RESETS)=' scripts/phaseb_series.sh)"
EDITS=$(grep "^$CONFIG_LABEL|" $CONFIG_FILE | cut -d'|' -f2)
OUT=$($PY -I scripts/gn_container.py $CID $BASE $RESETS $EDITS) || die "env edit failed"
echo "env vars now set: $(echo "$OUT" | grep '^envVars:' | tr ' ' '\n' | grep -cE '^[A-Z_0-9]+=')"
$PY -I scripts/gn_container.py $CID fexcorePreset=COMPATIBILITY | grep -E '^(graphicsDriverConfig|dxwrapper)' | cut -c1-200

step "9. pipeline store $STORE (warm it once when a pipeline book exists and was never warmed)"
$A shell "mkdir -p $STORE"
if [ "$WARM" != 0 ] && $A shell "ls $STORE/book/known-*.bin >/dev/null 2>&1" && ! $A shell "test -f $STORE/pipelines/warm-done.txt"; then
  bash scripts/warm.sh cache-razda-ih3 | tail -1           # `victory warm --used --jobs 4` via execArgs
  for i in $(seq 1 60); do $A shell "test -f $STORE/pipelines/warm-done.txt" && break; sleep 30; done
  bash scripts/after_warm.sh cache-razda-ih3                # book aside (~4 GB if loaded), execArgs back to run
else
  echo "no warm needed (no book, already warmed, or WARM=0); pipelines are made on first use otherwise"
fi

step "10. start ($MODE)"
case "$MODE" in
  setup)   echo "set up; app stopped" ;;
  measure) bash scripts/experiment.sh "A4p-fresh" "launch_from_scratch $DRIVER_NAME $EXE" ;;   # appends to logs/experiments.csv
  *)       bash scripts/run_prologue.sh 600 ;;                     # launch.sh + A presses + 10 s screenshots
esac
