#!/usr/bin/env bash
# offline_check.sh - push every shader of a VIctory shader store (or a list of
# .dxil/.dxbc/.spv files) through the phone's chain on the PC, in WSL:
#
#   VIctory DXIL --> dxil-spirv (vkd3d-proton 3.1 victory-s25 submodule, CLI with
#   vkd3d-like options) --> vkd3d's OpUnreachable post-pass (ce0e565) -->
#   Turnip (patched phone tree, host build, freedreno drm-shim posing as
#   Adreno 830 chip 0x44050001): spirv_to_nir (structured, then the
#   victory-s25 unstructured retry) + tu lowering + ir3, via a pipeline
#   creation (compute pipeline / graphics-pipeline-library piece per stage).
#
# Results per shader (CSV column "result"):
#   ok                          structured spirv_to_nir OK and pipeline compiled
#   unstructured_ok             structured parse failed, unstructured retry OK, compiled
#   both_fail                   structured and unstructured spirv_to_nir failed
#   unstructured_ok_compile_fail / compile_fail   vtn OK but tu/ir3 returned an error
#   crash:SIG@phase / timeout@phase   Turnip died (phase: vtn-structured,
#                               vtn-unstructured, post-vtn) or ran over the timeout
#   dxil_spirv_fail / dxil_spirv_crash:SIG / dxil_spirv_timeout   conversion step
#   unsupported-stage           hs/ds/gs SPIR-V (needs partner stages; not in the store)
#   bad-entry                   store entry did not decode
#
# Usage (inside WSL Ubuntu-24.04, as root):
#   offline_check.sh [options] <store dir | file.dxil|.dxbc|.spv|store entry ... | @listfile>
#   options: -j N (parallel jobs, default nproc)   -t SECS (per-step timeout, default 60)
#            --no-fix (skip the vkd3d OpUnreachable post-pass = vkd3d before ce0e565)
#            --keep fail|all|none (copy dxbc/spv/stderr of shaders to logs/offline_check_<ts>/, default fail)
#            --dxil-flags "..." (override dxil-spirv flags)   --tag NAME (suffix for output names)
#            --setup (build/rebuild the tools below, then exit)
#   From Windows: wsl -d Ubuntu-24.04 -- bash /mnt/c/Users/Pluto/Documents/ccc/scripts/offline_check.sh \
#                     /mnt/c/Users/Pluto/Documents/work/vcache-phone2/shaders
#   Outputs: /mnt/c/Users/Pluto/Documents/ccc/logs/offline_check_<ts>.csv
#            (hash,vkd3d_hash,stage,result,first_error,second_error) and offline_check_<ts>_summary.txt
#
# ---------------------------------------------------------------------------
# Build steps (what --setup does; tools land in ~/offline, Mesa in build-offline):
#   apt-get install -y cmake ninja-build gcc g++ libdrm-dev libvulkan-dev pkg-config \
#                      glslang-tools bison flex zlib1g-dev libzstd-dev libexpat1-dev spirv-tools python3
#   # 1. dxil-spirv CLI (native x86_64, same submodule commit vkd3d-proton uses)
#   cmake -G Ninja -S ~/vkd3d-proton/subprojects/dxil-spirv -B ~/offline/dxil-spirv-build \
#         -DCMAKE_BUILD_TYPE=RelWithDebInfo && ninja -C ~/offline/dxil-spirv-build dxil-spirv
#   # 2. Turnip for the host from the phone tree (release-like: NDEBUG as on the phone)
#   cd ~/banners-a8xx/turnip_workdir/mesa && PATH=~/mvenv/bin:$PATH meson setup build-offline \
#        -Dbuildtype=debugoptimized -Db_ndebug=true -Dvulkan-drivers=freedreno -Dfreedreno-kmds=msm \
#        -Dgallium-drivers= -Dplatforms= -Dtools=drm-shim -Dopengl=false -Degl=disabled -Dgles1=disabled \
#        -Dgles2=disabled -Dglx=disabled -Dgbm=disabled -Dllvm=disabled -Dvalgrind=disabled \
#        -Dlibunwind=disabled -Dbuild-tests=false -Dvulkan-layers= -Dvideo-codecs=
#   PATH=~/mvenv/bin:$PATH ninja -C build-offline
#     -> build-offline/src/freedreno/vulkan/libvulkan_freedreno.so (+ freedreno_devenv_icd.x86_64.json)
#     -> build-offline/src/freedreno/drm-shim/libfreedreno_noop_drm_shim.so
#   (after changing Mesa sources just re-run: ninja -C build-offline; build-android-aarch64 is untouched)
#   # 3. small helpers (sources next to this script in scripts/offline/)
#   gcc -O2 -o ~/offline/spvfix scripts/offline/spvfix.c         # vkd3d OpUnreachable post-pass
#   gcc -O2 -o ~/offline/vshx   scripts/offline/vshx.c           # VSH2 store entry -> DXBC + vkd3d hash
#   gcc -O2 -o ~/offline/tucc   scripts/offline/tucc.c -lvulkan  # compile one SPIR-V through Turnip
#   (dxil-spirv changes: edit ~/vkd3d-proton/subprojects/dxil-spirv, ninja -C ~/offline/dxil-spirv-build)
# ---------------------------------------------------------------------------
set -u

CCC=/mnt/c/Users/Pluto/Documents/ccc
SRC=$CCC/scripts/offline
TOOLS=${OFFLINE_TOOLS:-$HOME/offline}
MESA=${MESA_TREE:-$HOME/banners-a8xx/turnip_workdir/mesa}
MESA_BUILD=${MESA_BUILD:-$MESA/build-offline}
DXIL_SPIRV=${DXIL_SPIRV:-$TOOLS/dxil-spirv-build/dxil-spirv}
# vkd3d-like dxil-spirv options. Checked against the phone's own dumps
# (logs/run_20261127_171034_S1_death/spv): same CFG (labels, merges, branches,
# phis) and capabilities; only resource-access code differs (root signature).
DEFAULT_DXFLAGS="--bindless --enable-shader-demote --ssbo-srv --ssbo-uav --typed-uav-read-without-format --subgroup-size 64 128"
A830_CHIP_ID=44050001

# ------------------------------------------------------------------ worker
if [ "${1:-}" = "__worker" ]; then
   shift
   # env from parent: WORK DXFLAGS FIX TMO KEEP KEEPDIR + tool paths
   tu_env=(env VK_DRIVER_FILES="$MESA_BUILD/src/freedreno/vulkan/freedreno_devenv_icd.x86_64.json"
           VK_ICD_FILENAMES="$MESA_BUILD/src/freedreno/vulkan/freedreno_devenv_icd.x86_64.json"
           LD_PRELOAD="$MESA_BUILD/src/freedreno/drm-shim/libfreedreno_noop_drm_shim.so"
           FD_CHIP_ID=$A830_CHIP_ID MESA_SHADER_CACHE_DISABLE=true)
   csvq() { local s=${1//\"/\'}; s=${s//$'\r'/}; printf '"%s"' "${s:0:300}"; }
   signame() { local n=$(( $1 - 128 )); local s; s=$(kill -l $n 2>/dev/null) || s=$n; echo "SIG$s"; }
   # first vtn failure message of the structured attempt, then of the unstructured retry
   vtn_msgs() { awk 'BEGIN{p=0; s=""; u=""}
      /retrying with unstructured CFG/ {p=1}
      /^VKLOG error: .*SPIR-V parsing FAILED/ {getline; sub(/^[ \t]+/, "");
         if (p==0 && s=="") s=$0; else if (p==1 && u=="") u=$0}
      END{print s; print u}' "$1"; }
   for f in "$@"; do
      name=$(basename "$f"); key=${name%.*}; ext=${name##*.}
      [ "$ext" = "$name" ] && ext=""
      w=$WORK/$key.$BASHPID; mkdir -p "$w"
      stage=-; vh=-; result=""; e1=""; e2=""
      if [ "$ext" = spv ]; then
         spv=$f; vh=$key
      else
         if ! out=$("$TOOLS/vshx" "$f" "$w/in.dxbc" 2>&1); then
            read -r stage _ <<< "$out"; stage=${stage:--}
            printf '%s,%s,%s,%s,%s,\n' "$key" - "$stage" bad-entry "$(csvq "$out")"
            rm -rf "$w"; continue
         fi
         read -r stage vh <<< "$out"
         [ "$stage" = - ] && stage=dxbc
         timeout -k 2 "$TMO" "$DXIL_SPIRV" $DXFLAGS --output "$w/raw.spv" "$w/in.dxbc" > "$w/dxs.out" 2> "$w/dxs.err"
         rc=$?
         if [ $rc -ne 0 ] || [ ! -s "$w/raw.spv" ]; then
            if [ $rc -eq 124 ] || [ $rc -eq 137 ]; then result=dxil_spirv_timeout
            elif [ $rc -gt 128 ]; then result="dxil_spirv_crash:$(signame $rc)"
            else result=dxil_spirv_fail; fi
            e1=$(grep -v '^\s*$' "$w/dxs.err" "$w/dxs.out" 2>/dev/null | head -1 | cut -d: -f2-)
         else
            if [ "$FIX" = 1 ]; then "$TOOLS/spvfix" "$w/raw.spv" "$w/out.spv" 2> "$w/fix.err"
            else cp "$w/raw.spv" "$w/out.spv"; fi
            spv=$w/out.spv
         fi
      fi
      if [ -z "$result" ]; then
         timeout -k 2 "$TMO" "${tu_env[@]}" "$TOOLS/tucc" "$spv" > "$w/tu.out" 2> "$w/tu.err"
         rc=$?
         read -r _ vr tstage < <(grep -m1 '^RESULT' "$w/tu.out" || echo "RESULT - -")
         [ "${tstage:--}" != - ] && [ "$stage" = - -o "$stage" = dxbc ] && stage=$tstage
         [ "$ext" = spv ] && stage=${tstage:--}
         sfail=0; grep -q 'retrying with unstructured CFG' "$w/tu.err" && sfail=1
         uok=0; grep -q 'unstructured retry OK' "$w/tu.err" && uok=1
         ufail=0; grep -q 'unstructured retry failed too' "$w/tu.err" && ufail=1
         mapfile -t vm < <(vtn_msgs "$w/tu.err")
         if [ $rc -eq 124 ] || [ $rc -eq 137 ] || [ $rc -gt 128 ]; then
            if [ $sfail = 1 ] && [ $uok = 0 ] && [ $ufail = 0 ]; then phase=vtn-unstructured
            elif [ $uok = 1 ]; then phase=post-vtn
            else
               # crash/timeout with no retry message: structured vtn or later?
               # re-run once with TU_DEBUG=nir, which prints right after spirv_to_nir.
               timeout -k 2 "$TMO" "${tu_env[@]}" TU_DEBUG=nir "$TOOLS/tucc" "$spv" > /dev/null 2> "$w/tu.nir.err"
               if grep -q -m1 'translated nir' "$w/tu.nir.err"; then phase=post-vtn; else phase=vtn-structured; fi
               rm -f "$w/tu.nir.err"
            fi
            if [ $rc -eq 124 ] || [ $rc -eq 137 ]; then result="timeout@$phase"
            else result="crash:$(signame $rc)@$phase"; fi
            e1=${vm[0]:-}
            [ -z "$e1" ] && e1=$(grep -v 'retrying with unstructured\|^VKLOG warning\|MESA: warning' "$w/tu.err" | tail -1)
            e2=${vm[1]:-}
         elif [ "$vr" = unsupported-stage ]; then
            result=unsupported-stage
         elif [ "$vr" = 0 ]; then
            if [ $sfail = 1 ]; then result=unstructured_ok; e1=${vm[0]:-}; else result=ok; fi
         elif [[ "$vr" =~ ^-?[0-9]+$ ]]; then
            if [ $ufail = 1 ]; then result=both_fail; e1=${vm[0]:-}; e2=${vm[1]:-}
            elif [ $sfail = 1 ]; then result=unstructured_ok_compile_fail; e1=${vm[0]:-}
               e2=$(grep -v 'spirv_to_nir failed\|retrying with unstructured\|unstructured retry OK\|SPIR-V' "$w/tu.err" | grep -i 'error' | head -1)
            else result="compile_fail"
               e1=$(grep -v 'retrying with unstructured\|unstructured retry' "$w/tu.err" | grep -i 'error\|fail' | head -1)
            fi
            [ -z "$e1" ] && e1="VkResult $vr"
         else
            result="tucc_error:$vr"; e1=$(head -1 "$w/tu.err")
         fi
      fi
      printf '%s,%s,%s,%s,%s,%s\n' "$key" "$vh" "$stage" "$result" "$(csvq "$e1")" "$(csvq "$e2")"
      if [ "$KEEP" = all ] || { [ "$KEEP" = fail ] && [ "$result" != ok ]; }; then
         d=$KEEPDIR/$key; mkdir -p "$d"
         [ -f "$w/in.dxbc" ] && cp "$w/in.dxbc" "$d/$vh.dxil"
         [ -f "$w/out.spv" ] && cp "$w/out.spv" "$d/$vh.spv"
         for x in dxs.err tu.err tu.out; do [ -s "$w/$x" ] && cp "$w/$x" "$d/"; done
      fi
      rm -rf "$w"
   done
   exit 0
fi

# ------------------------------------------------------------------ setup
setup() {
   set -e
   mkdir -p "$TOOLS"
   command -v cmake >/dev/null || apt-get install -y cmake
   dpkg -s libdrm-dev libvulkan-dev >/dev/null 2>&1 || apt-get install -y libdrm-dev libvulkan-dev pkg-config
   if [ ! -x "$DXIL_SPIRV" ]; then
      cmake -G Ninja -S "$HOME/vkd3d-proton/subprojects/dxil-spirv" -B "$TOOLS/dxil-spirv-build" -DCMAKE_BUILD_TYPE=RelWithDebInfo
   fi
   ninja -C "$TOOLS/dxil-spirv-build" dxil-spirv
   if [ ! -f "$MESA_BUILD/build.ninja" ]; then
      (cd "$MESA" && PATH=$HOME/mvenv/bin:$PATH meson setup "$MESA_BUILD" \
         -Dbuildtype=debugoptimized -Db_ndebug=true -Dvulkan-drivers=freedreno -Dfreedreno-kmds=msm \
         -Dgallium-drivers= -Dplatforms= -Dtools=drm-shim -Dopengl=false -Degl=disabled -Dgles1=disabled \
         -Dgles2=disabled -Dglx=disabled -Dgbm=disabled -Dllvm=disabled -Dvalgrind=disabled \
         -Dlibunwind=disabled -Dbuild-tests=false -Dvulkan-layers= -Dvideo-codecs=)
   fi
   PATH=$HOME/mvenv/bin:$PATH ninja -C "$MESA_BUILD"
   gcc -O2 -o "$TOOLS/spvfix" "$SRC/spvfix.c"
   gcc -O2 -o "$TOOLS/vshx" "$SRC/vshx.c"
   gcc -O2 -o "$TOOLS/tucc" "$SRC/tucc.c" -lvulkan
   set +e
   echo "setup done"
}

# ------------------------------------------------------------------ main
JOBS=$(nproc); TMO=60; FIX=1; KEEP=fail; DXFLAGS=$DEFAULT_DXFLAGS; TAG=""
inputs=()
while [ $# -gt 0 ]; do
   case "$1" in
   -j) JOBS=$2; shift 2 ;;
   -t) TMO=$2; shift 2 ;;
   --no-fix) FIX=0; shift ;;
   --keep) KEEP=$2; shift 2 ;;
   --dxil-flags) DXFLAGS=$2; shift 2 ;;
   --tag) TAG=_$2; shift 2 ;;
   --setup) setup; exit $? ;;
   -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
   *) p=$1; [[ "$p" =~ ^[A-Za-z]:\\ ]] && p=$(wslpath "$p"); inputs+=("$p"); shift ;;
   esac
done
[ ${#inputs[@]} -gt 0 ] || { sed -n '2,32p' "$0"; exit 2; }
for t in "$DXIL_SPIRV" "$TOOLS/spvfix" "$TOOLS/vshx" "$TOOLS/tucc" \
         "$MESA_BUILD/src/freedreno/vulkan/libvulkan_freedreno.so" \
         "$MESA_BUILD/src/freedreno/drm-shim/libfreedreno_noop_drm_shim.so"; do
   [ -e "$t" ] || { echo "missing $t - run: $0 --setup" >&2; exit 2; }
done

TS=$(date +%Y%m%d_%H%M%S)
OUT=$CCC/logs/offline_check_${TS}${TAG}
CSV=$OUT.csv; SUM=${OUT}_summary.txt; KEEPDIR=$OUT
WORK=$(mktemp -d "${TMPDIR:-/tmp}/offline_check.XXXXXX")
LIST=$WORK/list
for p in "${inputs[@]}"; do
   if [ -d "$p" ]; then find "$p" -type f
   elif [ "${p:0:1}" = @ ]; then cat "${p:1}"
   else echo "$p"; fi
done | grep -v '\.\(log\|txt\|rs\)$' > "$LIST"
N=$(wc -l < "$LIST")
mkdir -p "$CCC/logs"
[ "$KEEP" != none ] && mkdir -p "$KEEPDIR"
echo "offline_check: $N inputs, $JOBS jobs, timeout ${TMO}s, fix=$FIX, dxil-spirv flags: $DXFLAGS" >&2
export WORK DXFLAGS FIX TMO KEEP KEEPDIR TOOLS MESA_BUILD DXIL_SPIRV
START=$(date +%s)
echo "hash,vkd3d_hash,stage,result,first_error,second_error" > "$CSV"
tr '\n' '\0' < "$LIST" | xargs -0 -P "$JOBS" -n 8 bash "$0" __worker > "$WORK/rows.csv"
sort "$WORK/rows.csv" >> "$CSV"
END=$(date +%s)

python3 - "$CSV" "$N" $((END-START)) "$DXFLAGS" "$FIX" > "$SUM" <<'PY'
import csv, sys, re, collections
path, n, secs, flags, fix = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], sys.argv[5]
rows = list(csv.DictReader(open(path)))
print(f"offline_check summary: {path}")
print(f"inputs {n}, rows {len(rows)}, {secs}s, dxil-spirv flags: {flags}, OpUnreachable post-pass: {'on' if fix=='1' else 'off'}")
print()
by = collections.Counter(r['result'] for r in rows)
st = collections.defaultdict(collections.Counter)
for r in rows: st[r['result']][r['stage']] += 1
print(f"{'result':40} {'count':>7}  by stage")
for k, v in by.most_common():
    print(f"{k:40} {v:7}  " + ' '.join(f"{s}={c}" for s, c in st[k].most_common()))
print()
norm = lambda s: re.sub(r'\b\d+\b', 'N', re.sub(r'%\w+', '%id', s)).strip()
groups = collections.defaultdict(list)
for r in rows:
    if r['result'] == 'ok': continue
    groups[(r['result'], norm(r['first_error']))].append(r)
print("failure reasons (result | first error | count | examples hash(vkd3d hash))")
for (res, err), lst in sorted(groups.items(), key=lambda kv: -len(kv[1])):
    ex = ', '.join(f"{r['hash'][:16]}({r['vkd3d_hash']})" for r in lst[:3])
    print(f"- {res} | {err or '-'} | {len(lst)} | {ex}")
    sec = collections.Counter(norm(r['second_error']) for r in lst if r['second_error'])
    for e, c in sec.most_common(3):
        print(f"      then: {e} ({c})")
PY
cat "$SUM"
echo "csv: $CSV" >&2
[ "$KEEP" != none ] && echo "kept artifacts: $KEEPDIR" >&2
rm -rf "$WORK"
