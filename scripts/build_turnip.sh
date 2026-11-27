#!/bin/bash
# Build Banners-Turnip A8xx (same recipe as release v27.0.0-20261127-r3) in WSL, optionally with our patches.
# Usage (in WSL): bash build_turnip.sh [extra patch files from patches/turnip/ applied after Banners' own]
set -e
sudo -n DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ninja-build patchelf unzip flex bison git perl python3-pip glslang-tools curl zip patch >/dev/null
[ -x ~/mvenv/bin/meson ] || { python3 -m venv ~/mvenv && ~/mvenv/bin/pip install -q meson==1.9.1 mako pyyaml packaging; }
cd ~
[ -d banners-a8xx ] || git clone -q -b A8xx https://github.com/The412Banner/Banners-Turnip banners-a8xx
cd banners-a8xx
# Same leg as release v27.0.0-20261127-r3 A8xx: .github/workflows/turnip_build_combined.yml (a8xx_gen8 + WinNative series via patches/common/apply_common.sh)
export BUILD_VERSION=vs25 EXTRA_PATCH="patches/a8xx_gen8.patch" EXTRA_SCRIPT="patches/a825_entry.py:patches/a8xx_shared_mem.py:patches/a8xx_no_double_threadsize.py" MESA_COMMIT=8972cf713c662e01eb8bb7855db0133b79f90292
[ -d turnip_workdir/mesa/.git ] && export SKIP_SOURCE_DOWNLOAD=1 && git -C turnip_workdir/mesa checkout -q . && git -C turnip_workdir/mesa clean -fdq -- src include  # untracked files from earlier patch runs make patch -N fail
for p in "$@"; do mkdir -p ourpatches; cp "$p" ourpatches/; done
export OUR_PATCHES="$(ls -d ~/banners-a8xx/ourpatches/*.patch 2>/dev/null | tr '\n' ' ')"
PATH="$HOME/mvenv/bin:$HOME/.local/bin:$PATH" bash ./build_turnip.sh 2>&1 | tail -30
ls -la turnip_workdir/*.zip
