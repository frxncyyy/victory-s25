#!/usr/bin/env bash
# Build ~/offline/dxil-spirv-turnip: the dxil-spirv CLI from the vkd3d-proton
# submodule, with the options the stock CLI forces on made to follow what
# vkd3d-proton passes on Turnip A830 (libs/vkd3d/device.c shader_extensions):
#   - DXIL_SPV_OPTION_BARYCENTRIC_KHR: stock CLI always TRUE; vkd3d only with
#     fragmentShaderBarycentric (Turnip: no) -> FALSE (AMD explicit-vertex path)
#   - SCALAR_BLOCK_LAYOUT supports_per_component_robustness: CLI TRUE; vkd3d only on AMD -> FALSE
#   - DENORM_PRESERVE_SUPPORT fp64: CLI TRUE; Turnip shaderDenormPreserveFloat64 = false -> FALSE
# when DXSPV_TURNIP=1 is in the environment (unset = stock CLI behaviour).
# The submodule tree is not modified: the patched copy of dxil_spirv.cpp lives
# in ~/offline/dxil-spirv-cli and links against ~/offline/dxil-spirv-build.
set -e
SRC=${DXIL_SPIRV_SRC:-$HOME/vkd3d-proton/subprojects/dxil-spirv}
B=${DXIL_SPIRV_BUILD:-$HOME/offline/dxil-spirv-build}
O=$HOME/offline/dxil-spirv-cli
mkdir -p "$O"
python3 - "$SRC/dxil_spirv.cpp" "$O/dxil_spirv_turnip.cpp" <<'PY'
import sys, re
s = open(sys.argv[1]).read()
T = 'getenv("DXSPV_TURNIP") ? DXIL_SPV_FALSE : DXIL_SPV_TRUE'
subs = [
 (r'(\{ \{ DXIL_SPV_OPTION_BARYCENTRIC_KHR \},\s*)DXIL_SPV_TRUE', r'\g<1>' + T),
 (r'(\{ \{ DXIL_SPV_OPTION_SCALAR_BLOCK_LAYOUT \},\s*DXIL_SPV_TRUE,\s*)DXIL_SPV_TRUE', r'\g<1>' + T),
 (r'(\{ \{ DXIL_SPV_OPTION_DENORM_PRESERVE_SUPPORT \},\s*DXIL_SPV_TRUE,\s*)DXIL_SPV_TRUE', r'\g<1>' + T),
]
for pat, rep in subs:
    s, n = re.subn(pat, rep, s)
    if n != 1:
        sys.exit("patch failed: " + pat)
if '#include <stdlib.h>' not in s:
    s = '#include <stdlib.h>\n' + s
open(sys.argv[2], 'w').write(s)
PY
cd "$B"
g++ -O2 -g -DNDEBUG -std=gnu++14 -fno-exceptions -fno-rtti -fvisibility=hidden \
   -I"$SRC" -I"$SRC/third_party/cli_parser" -I"$SRC/debug" -I"$SRC/third_party/SPIRV-Tools/include" \
   -I"$SRC/third_party/SPIRV-Cross" -c "$O/dxil_spirv_turnip.cpp" -o "$O/dxil_spirv_turnip.o"
g++ -O2 -g -o "$HOME/offline/dxil-spirv-turnip" "$O/dxil_spirv_turnip.o" -Wl,-rpath,"$B" \
   libdxil-spirv-c-shared.so.* libcli-parser.a third_party/SPIRV-Tools/source/libSPIRV-Tools.a \
   third_party/SPIRV-Cross/libspirv-cross-c.a libdxil-debug.a -lrt third_party/SPIRV-Cross/libspirv-cross-hlsl.a \
   third_party/SPIRV-Cross/libspirv-cross-msl.a third_party/SPIRV-Cross/libspirv-cross-cpp.a \
   third_party/SPIRV-Cross/libspirv-cross-glsl.a third_party/SPIRV-Cross/libspirv-cross-core.a \
   third_party/SPIRV-Cross/libspirv-cross-reflect.a
echo "built $HOME/offline/dxil-spirv-turnip"
