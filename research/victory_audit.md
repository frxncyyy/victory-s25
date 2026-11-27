# VIctory (fork) audit: running it on Android (Wine + Box64/FEX + vkd3d-proton + Adreno 830)

Repo: `C:\Users\Pluto\Documents\work\victory`, HEAD `4eb6cfd` (2026-11-27). Read-only audit: nothing in the repo was changed.
All paths below are relative to the repo root. `file:line` points at the code or doc that backs each statement.

Two kinds of statement appear here:
- **Repo facts**, each with a `file:line` citation.
- **Platform facts** about Wine, Box64/FEX, vkd3d-proton and Adreno. These come from general knowledge, not from this repo, and are marked *(verify)*. Check each one on the target device (`vulkaninfo`, Wine/Box64 versions) before relying on it.

---

## 0. Executive summary

- **Build**: pure Rust (pinned 1.98.1, `x86_64-pc-windows-msvc`). The only C/assembly is `blake3`'s MASM/C via the `cc` crate. No DXC, `dxil.dll` or Agility SDK at build time. A cross-build with `cargo-xwin` should work if `clang-cl`, `lld-link` and `llvm-ml` are on PATH. That is untested here.
- **Runtime needs** `d3d12.dll`/`d3d12core.dll` (vkd3d-proton), `dxgi.dll` (DXVK), **`d3dcompiler_47.dll`** (the layer's own SM 5.1 HLSL is compiled at run time with FXC), XInput, and a VC++/UCRT runtime. Translated shaders are DXIL that the layer writes and hashes itself, so `dxil.dll` is not needed at run time.
- **Memory**: the design keeps **separate CPU and GPU copies** of title memory. Title memory sits in host RAM. The layer keeps a host-RAM copy of each buffer, and big buffers also get a "card" copy plus a "before" twin. It also keeps host-RAM "windows", detiled host textures, and staging/scratch/upload buffers, and it caches idle command lists. On a unified-memory Adreno every one of these copies lands in the same 12 GB. Nothing in the code detects unified memory: `D3D12_FEATURE_ARCHITECTURE`/UMA is never queried.
  - PC: about 30 GB private + 10.5 GB VRAM (README.md:37). findings.md:96 says 40-46 GB private, of which list allocators are 9 GB, windows 7 GB and uploads 4 GB.
  - **6-7 GB is not reachable with switches alone.** A realistic floor with every lever pulled is about **11-15 GB**: the title's own Series S memory (about 7.6 GiB budget, console.rs:22-27), host textures, render targets, the remaining copies, and Wine, emulator and driver overhead.
  - To fit, the copies must go away: open title memory in place as GPU heaps. The repo has that path (VICTORY_INPLACE, renderer port 1), but it needs `OpenExistingHeapFromAddress(1)`, which on vkd3d-proton means `VK_EXT_external_memory_host` on Adreno *(verify)*.
- **Biggest platform risks**:
  1. Mesh shaders, SM 6.6 with directly indexed heaps, and `WaveSize(32)` are required, but Adreno runs 64/128-lane waves and there is no fallback for hosts whose smallest wave is above 32.
  2. Write tracking runs on page faults: kernel write-watch (emulated by Wine with SIGSEGV), read-only guards with a vectored handler that emulates the faulting store, and about 100k protection changes per second. Under x86 emulation each fault is expensive, and it needs exact x86 fault state.
  3. Physical-page views: about 100k single-page views plus guard splits push the Linux VMA count past Android's `vm.max_map_count=65530` *(verify)*.
  4. Placeholder APIs (`VirtualAlloc2`/`MapViewOfFile3`/`MEM_*_PLACEHOLDER`) and `MEM_WRITE_WATCH` need a recent Wine.
  5. A 30 s title watchdog.

---

## 1. Build

### 1.1 Toolchain and workspace
| Item | Value | Where |
|---|---|---|
| Rust | **1.98.1**, profile minimal, components rustfmt and clippy | rust-toolchain.toml:2-5 |
| Target | `x86_64-pc-windows-msvc` only | rust-toolchain.toml:3 |
| Edition / MSRV | 2024 / 1.88 | Cargo.toml:8-9 |
| Workspace | `crates/*`, `apps/*`, `xtask`; `tests/fixtures` excluded | Cargo.toml:1-5 |
| Cargo alias | `cargo xtask` only | .cargo/config.toml:1-2 |
| CI | `windows-latest`; clippy and tests with and without `--all-features` | .github/workflows/ci.yml |

### 1.2 C/C++ and native dependencies
- The project has no C/C++ sources. The only native compile is **blake3 1.8.7** through **cc 1.11.3** (Cargo.lock:83-103). On `*-windows-msvc`, blake3 assembles `c/blake3_*_x86-64_windows_msvc.asm` with MASM and compiles AVX-512 code (registry `blake3-1.8.7/build.rs:206-263`). If no compiler is found it falls back to pure Rust (`build.rs:345-356`).
  - cc 1.11.3 uses `llvm-ml` when `ml64.exe` is missing, for example when cross-compiling (registry `cc-1.11.3/src/lib.rs:93-97`).
- The `windows`/`windows-sys` 0.61/0.62 crates link through `windows-link` (raw-dylib), so no import libraries are needed for them (Cargo.toml:32-34).
- Explicit link directives: `#[link(name = "ntdll", kind = "raw-dylib")]` at host.rs:9005 and watch.rs:2049. Plain `#[link(name="kernel32")]` and `#[link(name="ntdll")]` at timeline/report.rs:19,24 need `kernel32.lib` and `ntdll.lib` from the Windows SDK.
- Linker: MSVC `link.exe` (README.md:88-90; docs/README-fxceless.md:237-239 "Desktop development with C++").

### 1.3 build.rs scripts (both pure Rust, no external tools)
- `crates/victory-gpu/build.rs:18-44`: BLAKE3 over the `victory-shader` sources, `shader_cache.rs`, `Cargo.lock` and `rust-toolchain.toml`, exported as `VICTORY_TRANSLATOR`. That value names which build of the translator made a cache entry.
- `crates/victory-shader/build.rs:31-65`: FNV hash of `src/**/*.rs`, exported as `VICTORY_SHADER_SOURCE_HASH`. It also collects every quoted `"VICTORY_*"` string as `VICTORY_SHADER_SWITCHES`; their run-time values join the shader key (emit/mod.rs:285-290).
- `tests/fixtures/hle-probe/build.rs` is for tests only.

### 1.4 External SDKs and DLLs
| Thing | Needed? | Where |
|---|---|---|
| DXC / `dxcompiler.dll` | No (only `dxc.exe` in a test, `VICTORY_PC_DXC`) | pipeline/host.rs:1126-1135 |
| `dxil.dll` (validator) | **Tests and `translate --validate` only**; "the translated shaders do not require it at runtime" | emit/validator.rs:1-6,120-151; docs/README-fxceless.md:299-315 |
| Agility SDK | Not used (no `D3D12SDKVersion` export anywhere). The in-box Windows 10 runtime refuses directly indexed heaps; the code only logs that | host.rs:1088-1100 |
| `d3dcompiler_47.dll` (FXC) | **Runtime**: `D3DCompile` compiles the layer's own `cs/ps/vs_5_1` passes (present blit, plane compose, indirect clamps, hash/compare, send, awake, ambient, tiles) | host.rs:1537-1543, compose.rs:62, indirect.rs:314,854, host/send.rs, ambient.rs |
| AMD FidelityFX DLL | Only for `-Fsr4K` (`amd_fidelityfx_upscaler_dx12.dll`); not usable on Adreno | modules/fidelityfx.rs:33; run.rs:71-85 |

Imports of the built `target\diag\victory.exe` (from `victory inspect --imports`):
- d3d12 (`D3D12CreateDevice`, `D3D12GetDebugInterface`, `D3D12SerializeVersionedRootSignature`), dxgi (`CreateDXGIFactory2`), d3dcompiler_47 (`D3DCompile`)
- `api-ms-win-core-memory-l1-1-6` (`VirtualAlloc2`, `MapViewOfFile3`), `-l1-1-5` (`UnmapViewOfFile2`)
- ntdll (`NtWriteVirtualMemory`, `NtQueryVirtualMemory`, `NtQueryInformationThread`, …)
- xinput1_4, winmm (`timeBeginPeriod`), mmdevapi, combase/ole32/oleaut32, bcrypt/bcryptprimitives
- VCRUNTIME140 and UCRT api-sets

### 1.5 Features and profiles
- Feature **`diagnostics`** (apps/victory/Cargo.toml:29-35) turns on:
  - debug and trace logs (victory-core/Cargo.toml:20-22)
  - D3D12 debug layer, GBV, DRED, WARP (host.rs:961-1015)
  - frame record/replay, the `replay` subcommand (main.rs:7-8, 177-180, 257)
  - stack dumps, profiler, `VICTORY_POKE`/`WATCH`/`CRASH_SAVE` (run.rs:245-391)
  - copystat, book, faultbook, ab and popwatch modules (gpu/src/lib.rs:27-99), the audio recorder
- `[profile.release]`: thin LTO, `codegen-units=1`, line tables (Cargo.toml:70-74).
- `[profile.diag]`: inherits release with `lto=false`, `codegen-units=16`; output goes to `target\diag` (Cargo.toml:76-83).
- `profile.dev.package."*"` uses opt-level 2 (Cargo.toml:64-67).
- README build line: `cargo build --locked --profile diag -p victory --features diagnostics` (README.md:97). **For the phone, use `--release` without `diagnostics`** (less CPU and memory overhead, no DRED). Use `diag` only to debug.

### 1.6 Cross-building with cargo-xwin
Expected to work (not tested here):
```
rustup toolchain install 1.98.1 --target x86_64-pc-windows-msvc
cargo install cargo-xwin
# clang-cl, lld-link and llvm-ml must be on PATH (LLVM). llvm-ml handles blake3's .asm (cc picks it up automatically)
cargo xwin build --locked --release -p victory --target x86_64-pc-windows-msvc
```
Caveats:
- The timeline/report.rs `#[link]` directives need `ntdll.lib` from xwin's SDK (it ships it).
- Optional `RUSTFLAGS="-C target-feature=+crt-static"` drops the VCRUNTIME140/UCRT dependency. This is not configured in the repo.
- `victory_core::ensure_outside_repo` compares against the **compile-time** workspace root (core/src/policy.rs:41-63). That is harmless on the phone.
- Building natively on Windows with VS Build Tools is the proven path (CI).

### 1.7 Files to ship next to `victory.exe`
- `victory.exe` (16.5 MB diag build). `victory.pdb` is optional; crash reports name `module+rva` without it (loader/crash.rs).
- `victory.toml`, looked for in the **current directory** (core/src/config.rs:4, 52-56), or point `VICTORY_CONFIG` at it, or set `VICTORY_GAME_DIR`/`CACHE_DIR`/`DATA_DIR` (config.rs:85-100). Defaults are `%LOCALAPPDATA%\victory\{cache,data}` (config.rs:142-149).
- In the Wine prefix:
  - vkd3d-proton `d3d12.dll` and `d3d12core.dll`, DXVK `dxgi.dll` (native overrides)
  - **native `d3dcompiler_47.dll`** recommended. Wine's builtin HLSL compiler may reject the layer's SM 5.1 sources *(verify)*.
  - xinput, and VC++ 2015+ runtime or Wine builtins.
- Game files: the title's executable with every DLL of the package and `MicrosoftGame.config` beside it (run.rs:109-161). Missing title DLLs stop `--execute` unless you pass `--unimplemented zero`.
- Cache contents copied from a PC (section 3): `<cache>/shaders/**` and `<cache>/pipelines/known-*.bin`/`early-pipelines.txt`. Do not copy `host-pipelines.bin`; it is driver-specific.

---

## 2. Launch

### 2.1 What scripts/play.ps1 does
1. Parameters: `-Exe` (mandatory), `-Safe`, `-RayTracing`, `-Fsr4K quality|balanced|performance`, `-Build diag|release` (default `diag`), `-More @{...}` (play.ps1:10-17).
2. Base environment (play.ps1:18-23):
   ```
   VICTORY_TEXTURE_NO_WAIT=1  VICTORY_RELAY=2           VICTORY_WIDE_BACK=1     VICTORY_CARD_REHASH_RUNS=1
   VICTORY_JOIN_COPIES=1      VICTORY_INDIRECT_WINDOW=1 VICTORY_RELAY_COPY=1    VICTORY_CARD_STEPS=2
   VICTORY_INDIRECT_BATCH=2   VICTORY_MAP_THREADS=1     VICTORY_TITLE_PRIORITIES=0 VICTORY_CARD_AWAKE=1
   VICTORY_SHOW_AFTER=1       VICTORY_AMBIENT=0.8
   ```
3. `-Build diag` adds `VICTORY_D3D12_DRED=light` (:24).
4. `-Safe` adds `VICTORY_UNDER_WIDE=0 VICTORY_LAND_ECHO=0`. Without `-Safe` it adds `VICTORY_THIN=1 VICTORY_JOIN_PARTS=8 VICTORY_UPLOAD_AHEAD=1` (:25-29).
5. `-RayTracing` adds `VICTORY_BVH_BUILDER=1` (:30). `-Fsr4K` adds `VICTORY_FSR_4K=<preset>` (:31). `-More` overrides (:32).
6. Removes every inherited `VICTORY_*` except `VICTORY_CONFIG`/`GAME_DIR`/`CACHE_DIR`/`DATA_DIR`/`FIDELITYFX_DIR` (:38-41).
7. Changes the current directory to the repo root so that `victory.toml` is found (:49).
8. Runs `target\<Build>\victory.exe run <resolved Exe> --execute` (:50). **It does not pass `--console`, so play.ps1 runs the Series X profile.**

### 2.2 Minimal launcher (no PowerShell)
1. Make sure the environment holds no stray `VICTORY_*` values.
2. Export the list in 2.1 and drop `VICTORY_D3D12_DRED` for a release build. Phone changes are in 2.4.
3. `cd` to the folder that holds `victory.toml`, or set `VICTORY_CONFIG=<path>`.
4. Run the command in 2.3.

### 2.3 Exact command: Series S, no ray tracing
```
victory.exe run "<GAME_DIR>\game_scarlett_master.exe" --execute --console series-s
```
- `--console series-s` is a value of `run` (main.rs:149-176, 183-186; run.rs:126-129). It reports 7,776 MiB of title memory (console.rs:22-27) and device type 0x60 (modules/xsystem.rs:167).
- Ray tracing stays off as long as `VICTORY_BVH_BUILDER` is unset (pipeline.rs:341).
- `-Fsr4K` requires Series X, so leave it out (run.rs:72).
- Default `--unimplemented trap` (main.rs:152). Title arguments go after `--` (main.rs:165-166).
- If the emulator does not report AVX2, add `VICTORY_SKIP_CPU_CHECK=1` (run.rs:12-40).

### 2.4 Suggested deltas for the phone (from the code; untested on device)
**Memory** (details in 4.11):
```
VICTORY_KEEP_FREED=0  VICTORY_TEXTURE_KEEP=0  VICTORY_TEXTURE_MAX=512  VICTORY_TEXTURE_BUDGET_MB=1024
VICTORY_TEXTURE_ROOM_PERCENT=50  VICTORY_RIPE_BLOCKS=2  VICTORY_WINDOW_KB=256  VICTORY_WINDOW_TAILS=1
VICTORY_WINDOW_BUDGET_MB=768  VICTORY_LATE_WAIT_LISTS=64  VICTORY_SUBMIT_DEPTH=16  VICTORY_SNAPSHOT_POOL=8
VICTORY_RESIDENCY=1  VICTORY_RESIDENCY_LIMITED=1  VICTORY_TEXTURE_STAGE_MB=48  VICTORY_MEMORY_CARD_MB=256
VICTORY_CARD_ROOM_FOR_TARGETS_MB=1024
```
**CPU, power and thermals**:
```
VICTORY_CARD_AWAKE=0 (play.ps1 sets 1: a busy GPU loop)  VICTORY_THIN_THREADS=4  VICTORY_UNDER_THREADS=3
VICTORY_VIEW_THREADS=2  VICTORY_LAND_THREADS=1  VICTORY_PIPELINE_WORKERS=3  VICTORY_FAST_CORES=0
VICTORY_PIPELINE_WAIT_MS=150  VICTORY_SCREEN_WAIT_MS=5000
```
Keep `VICTORY_SAFE_COPY` on (default). With it off, copies go through `ReadProcessMemory`/`NtWriteVirtualMemory`, which in Wine are wineserver round trips *(verify)* (host.rs:8990-9002, 9033-9056).

Experiments:
- `VICTORY_OUTPUT=1280x720` (tested only on Series X, resolution.rs:49-61)
- `VICTORY_CARD_BUFFERS=0` with `VICTORY_KEEP_SNAPSHOTS=1`, the UMA trade in 4.11 #6
- `VICTORY_PORT_DESCRIPTORS=1`, which lowers CPU use (README.md:60)

---

## 3. Shader pipeline

### 3.1 `victory shaders [paths] [--jobs N] [--list file]`
- Defaults to the configured game directory (main.rs:111-130, 242; translate.rs:417-477).
- Scans every file up to 2 GiB (apps/victory/src/shader.rs:15), including containers inside archives, de-duplicates by BLAKE3, and translates each through `victory_gpu::shader_cache::precompile` into the store.
- Entries an older translator build made are translated again and the changes counted (shader_cache.rs:1-17, 157-169).
- Jobs default to every logical core (translate.rs:158-162). About 4.5-6.5 min on a 24-thread PC (docs/README-fxceless.md:112-120).
- About 25,985 shaders are used; 25,790 translate (README.md:36).
- **It opens the D3D12 device first** ("what the card can do decides the form of some programs", shader_cache.rs:157-161). The CPU does the translation; the device only supplies host facts.

### 3.2 `victory translate [paths] --warm <hashes-file|all> [--jobs N]`
- Same store. Per-worker host wave override through **`VICTORY_HOST_WAVE`** or `VICTORY_HOST_MAX_WAVE` (main.rs:226-240; translate/host_wave.rs:1-47; lower.rs:1582-1590).
- `VICTORY_VIEW_LIMIT=<null slot>` is set before translation (main.rs:228-231). It is **overwritten** whenever a real D3D12 device opens, because `probe_view_limit` runs when the key is built (shader_cache.rs:86-89; descriptor/host.rs:1557-1592).
- `VICTORY_WARM_SECONDS` caps the run time (translate.rs:183-186).

### 3.3 `victory warm [--used] [--jobs N] [--limit N] [--again]`
- Builds **host D3D12 pipelines** (driver compiles) so the driver's on-disk cache has them (main.rs:131-147, 244; warm.rs:1-120).
- `--used` keeps only the pipelines earlier runs drew with (`pipelines/early-pipelines.txt`; warm.rs:79-80; pipeline/library.rs:441,650).
- The keys come from `known-shaders.bin`/`known-pipelines.bin`, which runs with `VICTORY_PIPELINE_BOOK=1` record (pipeline/known.rs:36-47).
- Runs child processes of `victory warm --these`, 40 pipelines each, with a 180 s hang limit. Jobs default to 2/3 of the cores (warm.rs:17-20, 81-82).
- Crashes are logged to `warm-bad.txt`, `VICTORY_WARM_BAD=0` ignores it (known.rs:39,264).
- **It needs the target GPU and driver**, so it must run on the phone. Under Wine each child is a full Wine process with its own vkd3d device. Use `--jobs 1-2`.

### 3.4 Where the store lives and how it is keyed
- `<cache_dir>/shaders/` holds the translations: `victory-pipeline`'s content-addressed store at `<2 hex>/<62 hex>` (pipeline/src/cache.rs:44-48).
- `<cache_dir>/pipelines/` holds `host-pipelines.bin` (the D3D12 pipeline library, mapped), `early-pipelines.txt`, `slow-pipelines.txt`, `known-*.bin`, `warm-*.txt` (d3d12x.rs:86-91; library.rs:436-441,714; known.rs:36-39).
- `<cache_dir>/images/` holds the patched title image copy that `LoadLibraryExW` maps, about 115 MB (run.rs:69,87; loader/windows.rs:55-70).
- An entry key is `blake3(converter id, version, build-key ‖ container)` (cache.rs:15-22; shader_cache.rs:226-236). The **build-key** contains:
  - `TRANSLATOR_VERSION`, the entry format, the loop limit, group-sync mode, 13 named switches, the `SHADER_OPT` bits and `PORT_CBV` (shader_cache.rs:91-142)
  - **host settings**: `[host_max_wave, view_heap_limit, raw_views, host_rdna]` (shader_cache.rs:144-148; lower.rs:1517-1519)
- **Offline translation on another PC is possible, but the keys must match.**
  - On vkd3d-proton the view heap likely caps at 1,000,000 *(verify)*. The probe then picks `PORTABLE_VIEWS`, giving limit 999,999 and `raw_views=0` (descriptor/host.rs:1522-1592), the same as NVIDIA.
  - An **AMD PC** with 2^21/2^22 heaps produces different keys, so the store would not hit on the phone. An **NVIDIA PC** matches except for the wave width.
  - Recipe: on an NVIDIA PC with the same commit and the same `VICTORY_*` values as the phone run, run
    ```
    VICTORY_HOST_WAVE=<WaveLaneCountMax the phone logs ("host wave lanes", host.rs:1051)> victory translate --warm all
    ```
    then copy `<cache>/shaders/` to the phone's cache directory.
  - Check the hit rate on the phone. The log reports cache hits and misses (shader_cache.rs:70-72, 252-261).
- **`victory shaders` cannot take the override**: it uses plain `s.spawn` (translate.rs:432-434), so only `translate --warm` takes `VICTORY_HOST_WAVE`.

### 3.5 Store size
- Not measured here (no cache on this PC). Estimate: about 26k entries of DXIL plus metadata, on the order of **0.5-2 GB** per translator version.
- Old builds pile up: 16 GB once accumulated (shader_cache.rs:5-7).
- The pipeline library file reached about 1.5 GB on the PC (library.rs:367-373 comment, "1,490 MB").

### 3.6 Is DXIL produced, and is it signed?
- **Yes, DXIL is produced by the layer's own emitter.** It writes LLVM bitcode (emit/bitcode*.rs) inside a DXIL part with header version 0x106 (SM 6.6) and the SFI0 feature flags (emit/shader.rs:913-958), plus ISG1/OSG1/PSV0.
- The container hash is the D3D12 MD5 variant, computed by the layer (emit/container.rs:334-395). **No `dxil.dll` signing.**
- vkd3d-proton does not check the hash. It needs **dxil-spirv to accept the hand-written bitcode** *(verify; this emitter was only exercised against Microsoft's runtime and drivers)*.
- vkd3d-proton features the DXIL can ask for:
  - SM 6.6 resource and sampler heap indexing (`ResourceDescriptorHeap`; SFI0 0x200_0000/0x400_0000), which needs `VK_EXT_mutable_descriptor_type` or descriptor buffers
  - wave ops (0x4000) and `WaveSize` (VK_EXT_subgroup_size_control)
  - Int64 (0x8000), **64-bit typed and heap atomics** (0x40_0000/0x1000_0000)
  - barycentrics (0x2_0000), ROVs (0x1000), doubles (0x1), stencil ref (0x200), typed UAV loads (0x800), UAVs in every stage (0x4)
  - Each of these needs the matching Vulkan feature on Adreno *(verify)*. Adreno has no fp64. ROV needs fragment shader interlock, barycentrics need `VK_KHR_fragment_shader_barycentric`, 64-bit image atomics need `VK_EXT_shader_image_atomic_int64`.
- The layer's internal passes are DXBC SM 5.1 from FXC, converted by vkd3d-shader.

---

## 4. Memory

### 4.1 How title memory is reserved and committed
| What | API and flags | Notes | Where |
|---|---|---|---|
| Title virtual memory (`XMemVirtualAlloc`) | `VirtualAlloc2` with `MEM_ADDRESS_REQUIREMENTS`: [4 GiB, 2^40), or below 4 GiB for 32-bit, 2 MiB alignment for 2 MiB pages | All private memory whose address the layer chooses is **`MEM_WRITE_WATCH`**. Requests for 64 KiB-page memory become `MEM_RESERVE_PLACEHOLDER`. 2 MiB/64 KiB console bits are stripped: **no large pages** | modules/xmem.rs:78-191 (WW at :131-139; placeholder :111-124) |
| `XMemAllocDefault` | Rust global allocator (host heap, above 2^40 on Windows), or `VirtualAlloc` for 32-bit requests | | xmem.rs:326-358 |
| Physical pages (`XMemAllocatePhysicalPages`) | **One pagefile section per call**: `CreateFileMappingW(SEC_RESERVE)`; **under Wine `SEC_COMMIT`** for the whole section | The title asks for about 6.1 GiB at once. Under Wine a committed section is "a sparse file, free until touched" | xmem.rs:641-717 (Wine branch :662-666) |
| Mapping (`XMemMapPhysicalPages[Scatter]`) | `VirtualFree(MEM_RELEASE\|MEM_PRESERVE_PLACEHOLDER)` to split, then `MapViewOfFile3(MEM_REPLACE_PLACEHOLDER)`, then `VirtualAlloc(MEM_COMMIT)` on the view (skipped on Wine); unmap with `UnmapViewOfFile2(MEM_PRESERVE_PLACEHOLDER)` | Up to 8 (default) or 16 threads map side by side | xmem.rs:1189-1290, 1399-1441, 1712-1796 |
| **Section "window"** | One extra `MapViewOfFile` of **the whole section**, kept open, used for DirectStorage writes | **Aliases** every title view of the same pages (address space only, no extra RAM). `VICTORY_SECTION_WINDOW=0` turns it off | xmem.rs:403-445 |
| Per-write views | `View::map`: temporary `MapViewOfFile` and commit | | xmem.rs:732-783 |
| Port 1 view | With `VICTORY_PORT_CONSTANTS=1`: another `MapViewOfFile` of the 185 MB 32-bit heap's section, opened as a D3D12 heap | Pages are locked while the heap stands (512 MB cap) | port.rs:1-79, 350-360 |
| Low upload arenas | `VirtualAlloc2` with `MEM_WRITE_WATCH` in [4 GiB, 2^37), 4 MiB arenas | | upload.rs:21, 60-85 |

**View aliasing that Wine may handle poorly:**
- The title shows one physical page at many addresses: about 100,000 views of one page (xmem.rs:408-412). A page can show in more than `MANY_VIEWS=64` places (watch.rs:2964-2965).
- The layer adds its own whole-section window (xmem.rs:403-445) and port-1 views (port.rs:350-360).
- Guards set every view of a page read-only together (`VICTORY_VIEW_GUARD`, watch.rs:2950-2972). That means about 100,000 protection changes per second (xmem.rs:1409-1412).
- A street holds about 231k-250k address regions (watch.rs:2024; copystat.rs:602).
- On Linux every distinct view or protection run is a VMA. **Android's default `vm.max_map_count` (65,530) is likely to be exceeded**, and mmap/mprotect then fail with ENOMEM *(verify; needs root to raise)*.
- Wine backs anonymous sections with a temp file (`anonmap.*`) in the wineserver directory, unless the build uses memfd *(verify)*. If that directory is on flash rather than tmpfs, the about 6 GB page pool becomes file-backed page cache. That means write-back I/O, but the pages can also be reclaimed.

### 4.2 Write tracking (how the layer notices title CPU writes)
- **Kernel write-watch**: `GetWriteWatch(WRITE_WATCH_FLAG_RESET)` and `ResetWriteWatch` over title private memory once per submission (watch.rs:640-720). About 7,000 pages are written per frame, at about 1.4 µs each on Windows (watch.rs:896-903).
  - Wine emulates write-watch with read-only pages and SIGSEGV *(verify)*, so **each first write to a page after a reset is a signal**. Under Box64 that signal runs Wine's handler as emulated x86.
- **Guards on physical-page views** (they cannot be write-watched): each 64 KiB block is set `PAGE_READONLY` (watch.rs:3035-3085, 3195-3210). The vectored handler (`AddVectoredExceptionHandler(1)`, watch.rs:3757-3858) then:
  - reads `ExceptionInformation[0]==1` (a write)
  - either **emulates the faulting store** (`titlewrite::store`, watch.rs:3809-3815) or opens the block
  - can redirect `Rip` for `safecopy` faults (watch.rs:3776-3781)
  - Measured: 350-586 such faults per frame (watch.rs:2275-2280; watch.rs:1495-1500).
- **Under emulation this is fragile.** It needs the emulator to deliver the correct x86 write flag and an exact register context at the faulting instruction *(verify for Box64 and FEX)*.
- `PAGE_GUARD` is re-armed for the title's own guard pages (watch.rs:3870-3885).
- Code patches that "look before they write" (`VICTORY_WRITE_SITES`) generate AVX2 stubs (loader/write_sites.rs:1-15, 100-130).

### 4.3 Host copies of title memory (the duplication)
| Copy | Memory | Size and limits | Where |
|---|---|---|---|
| **Buffer copy** (`Shadow`) | `shared_buffer`: CUSTOM heap, WRITE_BACK, L0, UAV, mapped | One per title buffer used, its full size | shadow.rs:1-16, 26-104; host.rs:10113-10168 |
| CPU "before" snapshot | `Vec<u8>` with room for the whole copy (only declared ranges touched) | Per written copy | shadow.rs:59-64 |
| **Card copy** (default on) of buffers ≥ min size: `Card.staging` (CPU side, RAM) + card buffer (VRAM) + `Card.before` twin (VRAM) | Limit (min/max) by VRAM budget: ≤12 GiB gives 16 MiB/**512 MiB**, 16 GB gives 4/2048, ≥20 GiB gives 1 MiB/≤8 GiB; twins not counted | 3 copies of each big buffer, plus the title's own | shadow.rs:106-148, 164-246 |
| **Windows** (title memory outside buffers) | `shared_buffer` on a **4 MiB grid** | PC: 803 windows = 3.3 GB, of which ≤1.6 GB was ever read; 2.7-7 GB in other runs | shadow.rs:5327-5346, 5370-5398; copystat.rs:648-651; findings.md:96 |
| Memory by address (RT/BVH) | staging (`shared_buffer`) + UAV buffer on the card | ≤ `VICTORY_MEMORY_CARD_MB`, default 4 GiB on the card | shadow.rs:5466-5520; memory.rs:84-101 (64 MiB arenas, ≤3 GiB pages) |
| Snapshot pool | `Vec` buffers | Up to 1,024 buffers kept, 512 MiB kept in total | shadow.rs:1300-1325 |
| Kept snapshots (off) | `Vec` | `VICTORY_KEEP_SNAPSHOTS_MB`, default 256 | shadow.rs:2665-2697 |
| Relay fetches | READBACK buffers | About 94 MB per frame of pieces | host.rs:2660-2680, 9100-9140 |
| Descriptor mirrors | Host heaps of 1M, 2^21 or 2^22 descriptors, plus Rust records | Tens to hundreds of MB | descriptor/host.rs:1522-1625 |

### 4.4 Upload, staging, scratch and command lists
- **Idle host lists**: up to **512 lists with 256 MiB of scratch** kept (list.rs:236-242). Each list has 2 allocators and 2 lists plus budget and argument buffers (list.rs:224-232). "lists' allocators 9 GB" (findings.md:96).
- **Lists in flight**: `VICTORY_LATE_WAIT_LISTS` 256 (host.rs:2770-2782), `VICTORY_SUBMIT_DEPTH` 64 (about 2 frames), `VICTORY_SUBMIT_FRAMES` 1 (queue/behind.rs:710-723).
- **Scratch chunks**: 4 MiB each, the first one 256 KiB. Spare chunks kept: 128 MiB, or **1 GiB while `VICTORY_KEEP_FREED`** is on (the default) (host.rs:2022-2042).
- **Texture staging**: 96/192/256/384 MiB per frame depending on the VRAM budget (draw.rs:4697-4706; draw.rs:2269-2283). `VICTORY_RESIDENCY` admission control (residency.rs:1-11, 95-123). 64 MiB staging blocks (residency.rs:85-90). "uploads 4 GB" (findings.md:96).
- Ever-made counters: 42,607 upload buffers, 77.9 GB in 5 minutes on the PC (host.rs:862-866).
- The "ahead" copy queue is at most 512 MiB per submission (host/upq.rs:45); the texture "ahead" queue is 96 MiB (texture/ahead.rs:35).
- DirectStorage staging: 32 MiB, as the title asks (`VICTORY_DSTORAGE_STAGING_MB`), with one file handle per core per file (dstorage.rs:229-245, 323-333).

### 4.5 Textures (conversion and caches)
- Every title texture that is used gets a **detiled host copy** (DEFAULT heap). The title's tiled bytes stay in title memory, so each texture is held twice.
  - Recorded frames: 6.3-6.7 GB of placed-texture host copies, 1.2-1.6 GB of them levels actually shown (resource.rs:1245-1255).
  - Placed textures: 18,639 copies, 2.5 GB, before the sweep existed (resource.rs:2100-2118).
- Largest mip is capped (`VICTORY_TEXTURE_MAX`): default 1024, 512 from 92 % of the VRAM budget, 256 from 97 % (resource.rs:1300-1325).
- A host-texture floor of 2 GiB (or a quarter of the budget) is always allowed (resource.rs:1754-1764). Admission at 90 % of the budget (resource.rs:1766-1800, 1857-1870). 3 GiB is kept free for render targets (resource.rs:1813-1834; render targets measured at 2.3-3.1 GB, Series X 1440p).
- Idle textures are kept **600 s while VRAM is under 68 %** (`VICTORY_TEXTURE_KEEP`, host.rs:186-230). One session freed 31 GB of idle textures after 5 s and had to recreate 12 GB (host.rs:190-191).
- Texture **block pool**: 64 MiB heaps, **12 blocks made ahead** (`VICTORY_RIPE_BLOCKS`) (pool.rs:30, 95-107).
- Optional `VICTORY_TEXTURE_STORE`: a disk store that keeps up to **4 GiB** in memory (texstore.rs:36, 92). Off by default; leave it off.
- `VICTORY_LEVELS_ON_DEMAND`: tiled resources, so only held levels take memory (saved 2.2-3.1 GB on the PC). Needs `TiledResourcesTier ≥ 2` (tiles.rs:81-96, 834; docs/README-fxceless.md:68-71, 102-105).
- BCPack is decoded on the CPU into BC (formats/bcpack.rs). Host BC textures need `textureCompressionBC` on Adreno *(verify)*.

### 4.6 Pipelines and shaders
- `host-pipelines.bin` is mapped (`VICTORY_LIBRARY_MAP`, on). It reached 1,490 MB resident a minute into a run. `VICTORY_LIBRARY_TRIM` (on) lets its pages go after 10 s without loads (pipeline/library.rs:80-100, 360-380).
- The driver's own shader cache was a 2.0 GB mapping on the PC (copystat.rs:651-652).
- Shader containers and translations are also kept in memory (counted in the copystat line at :846).

### 4.7 Big diagnostics-only buffers (do not enable on the phone)
- `VICTORY_RECORD`: the capture holds a copy of every byte the frame reads plus 1 GB or more of read-backs. 9 GB captures, 5.4 s stalls (docs/replay.md:34-39).
- Timeline: 1M events (timeline/record.rs:62). Book and faultbook keep per-object history (gpu/src/book.rs:1-20).
- The `Counting` allocator sits in front of the system heap in diagnostics builds (copystat.rs:354-361).

### 4.8 GPU heaps and residency
- Descriptor heaps:
  - The probe tries 2×2^21 (raw twins), then 2^21, else 1,000,000 views (descriptor/host.rs:1522-1592).
  - Dynamic slots: 2^18 to 2^20 (descriptor/host.rs:1595-1625).
  - RTV/DSV rings (host.rs:1061-1074).
- Resources are created `CREATE_NOT_RESIDENT`, then `MakeResident` and a wait (`VICTORY_WAIT_RESIDENT`, host.rs:232-240, 10150-10160).
- `VICTORY_KEEP_FREED` (on) keeps GPU memory that was given while there is room (host.rs:386-392).
- **GPU resources do duplicate title memory.** No GPU resource aliases title memory unless `VICTORY_INPLACE` or port 1 is on (inplace.rs:1-60, 89-98; port.rs:25-36).

### 4.9 Anchors measured on the PC
| Source | Figures |
|---|---|
| Series X, run 30 (copystat.rs:645-652) | 18 GB private: title heaps 4.6, process heap 2.6, windows 2.7, pipeline library 0.46. Mapped: page pool 6.2, driver shader cache 2.0 |
| findings.md:96 | 40-46 GB private: list allocators 9, windows 7, uploads 4 |
| README.md:37 | About 30 GB private, 10.5 GB VRAM |
| README.md:48 | RTX 3090, Series S: 10-10.2 GB VRAM |

### 4.10 Top 15 memory reduction levers (estimated for Series S on a 12 GB UMA phone)
Savings are rough. They are extrapolated from the PC figures cited and **overlap**, so do not add them up. "Switch" means an environment value; "code" means a change, which this audit did not make.

| # | Lever | Switch or code | Estimated saving | Notes |
|---|---|---|---|---|
| 1 | **Series S profile** | `--console series-s` (main.rs:161-162) | 4-8 GB vs Series X default | Title budget 7.6 vs 13.5 GiB (console.rs:22-27); smaller render targets |
| 2 | **Fewer idle and in-flight host lists** (allocators) | `VICTORY_LATE_WAIT_LISTS=64`, `VICTORY_SUBMIT_DEPTH=16`. Code: `IDLE_MOST` (512, 256 MiB) to (64, 64 MiB) at list.rs:242 | 2-6 GB | "lists' allocators 9 GB" (findings.md:96). vkd3d-proton allocator retention differs *(verify)* |
| 3 | **Stop hoarding freed memory** | `VICTORY_KEEP_FREED=0` (host.rs:389-392): spare scratch 1 GiB to 128 MiB (host.rs:2028-2030), RAM caches 300 s to ≤10 s (host.rs:404-428) | 1-2 GB | |
| 4 | **Cap texture size and budget** | `VICTORY_TEXTURE_MAX=512` (resource.rs:1303-1325), `VICTORY_TEXTURE_BUDGET_MB=1024` (resource.rs:1777-1781), `VICTORY_TEXTURE_ROOM_PERCENT=50` (:1863-1870). Code: the 2 GiB floor at resource.rs:1758-1764 | 1.5-4 GB | Softer picture |
| 5 | **Don't keep idle textures** | `VICTORY_TEXTURE_KEEP=0` (host.rs:192-230) | 0.5-3 GB | Matters if vkd3d-proton reports a large UMA budget |
| 6 | **Drop card-side buffer copies on UMA** | `VICTORY_CARD_BUFFERS=0` (shadow.rs:164-167), or `VICTORY_CARD_BUFFERS_MB=128` (shadow.rs:216-246) | 0.5-1.5 GB | Moves shader-write detection to CPU compares; pair with `VICTORY_KEEP_SNAPSHOTS=1` (shadow.rs:2665-2697). Code: detect UMA (`D3D12_FEATURE_ARCHITECTURE1`) and merge CPU and card sides |
| 7 | **Smaller windows** | `VICTORY_WINDOW_KB=256` (shadow.rs:5327-5357), `VICTORY_WINDOW_TAILS=1` (:5370-5385), `VICTORY_WINDOW_BUDGET_MB=768` (:2950-2960) | 1-3 GB | ≤1.6 of 3.3 GB was ever read (shadow.rs:5331-5336) |
| 8 | **Fewer pre-made texture blocks** | `VICTORY_RIPE_BLOCKS=0..2` (pool.rs:95-107; 64 MiB each) | 0.6-0.75 GB | 12 ripe blocks were added against a device loss |
| 9 | **Less staging and upload** | `VICTORY_TEXTURE_STAGE_MB=48` (draw.rs:2269-2283), `VICTORY_RESIDENCY=1`, `VICTORY_RESIDENCY_LIMITED=1` (residency.rs:1-11, 118-123) | 0.5-2 GB | "uploads 4 GB" (findings.md:96) |
| 10 | **Lower output resolution** | `VICTORY_OUTPUT=1280x720` (resolution.rs:44-61) | 0.5-1.5 GB of render targets | Only verified on Series X |
| 11 | **Use title memory in place (zero-copy)** | `VICTORY_INPLACE=1`/`2` (inplace.rs:89-98), `VICTORY_PORT_CONSTANTS=1` (port.rs:1-79) | 2-5 GB, the only path to big wins | Needs `OpenExistingHeapFromAddress`/`OpenExistingHeapFromAddress1` (inplace.rs:240-242), which vkd3d-proton implements with `VK_EXT_external_memory_host` *(verify on Adreno)*. Locks pages (`VICTORY_INPLACE_MB` 4096) |
| 12 | **Tiled "levels on demand"** | `VICTORY_LEVELS_ON_DEMAND=1` (tiles.rs:81-96) | 2-3 GB if supported | Needs `TiledResourcesTier ≥ 2`, which means sparse residency on Adreno; likely unavailable *(verify)* |
| 13 | **Smaller snapshot pool** | `VICTORY_SNAPSHOT_POOL=8` (shadow.rs:1300-1325) | ≤0.5 GB | |
| 14 | **Cap by-address arenas** | `VICTORY_MEMORY_CARD_MB=256` (shadow.rs:5484-5490) | 0-1 GB | Small with ray tracing off |
| 15 | **Release build and no diagnostics** | `cargo build --release` (Cargo.toml:70-74); never `VICTORY_RECORD`/`TEXTURE_STORE`/`KEEP_SNAPSHOTS_MB` large | 0.1-0.5 GB plus CPU | replay.md:34-39; texstore.rs:36 |

Not reducible by switches:
- the title's own touched memory (the sections are sparse, so only touched pages count)
- the emulator's JIT cache for a roughly 115 MB title image (run.rs:89-92)
- Wine and wineserver, vkd3d-proton and the Adreno driver
- Budget about 1-2 GB for these *(estimate)*.

---

## 5. Platform assumptions likely to break or be slow

### 5.1 CPU ISA
- **AVX2 required**: checked before the title runs; `VICTORY_SKIP_CPU_CHECK=1` bypasses the check (run.rs:12-40, 54-56).
  - Title code is Zen 2: AVX2/FMA/BMI/F16C (loader/lib.rs:3-5).
  - The layer uses AVX2 with runtime checks in shadow.rs:2161-2171, 2229-2243, host/torn.rs:171-216 and write_sites.rs:116.
  - **Without a check** in safecopy.rs:309-330 (`differ`), which assumes AVX2.
  - `cmpxchg16b` is checked (console_insn.rs:188).
  - No AVX-512 in the layer; blake3 dispatches at run time.
- Zen-only instructions are **emulated in the vectored handler** and then patched into the code (self-modifying code):
  - `clzero` and its loops, `monitorx`/`mwaitx`, `rdpru`, `rdpid`, SSE4a `extrq`/`insertq`, `clwb` (console_insn_decode.rs:9-34; console_insn.rs:49-80)
  - Before patching: 25,000 exceptions per second (console_insn.rs:71-76).
  - The emulator must raise SIGILL for these and support writes to code pages *(verify)*.
- Snapdragon 8 Elite cores have NEON but **no SVE**, so 256-bit AVX2 runs as pairs of 128-bit operations *(verify)*.
- The title and the layer rely on x86 TSO. Box64 `STRONGMEM` and FEX TSO emulation cost speed *(verify)*.

### 5.2 Exceptions and fault-based machinery (high cost under emulation)
Vectored handlers:
- crash reporter (crash.rs:118-132)
- guards and write faults (watch.rs:3757-3858)
- driver-compiler crash guard (pipeline/make.rs:199-222)
- console instructions

Fault volume on the PC:
- about 7,000 write-watch pages per frame (watch.rs:896-903)
- 350-586 guard faults per frame
- about 100k `VirtualProtect` calls per second (xmem.rs:1409-1412)

Under Box64 with an x86-64 Wine, each fault is a host signal passed through the emulated Wine dispatcher, likely 10-50 µs *(estimate)*. That could be about 100-300 ms per frame. FEX or Box64 with an ARM64EC Wine (native ntdll) would be cheaper *(verify)*.

Two hard requirements:
- the write bit in the exception record (watch.rs:3783-3787)
- an exact context: the handler emulates the store and advances `Rip` (watch.rs:3809-3815; safecopy failing exits at safecopy.rs:399-416)

The compiler-crash guard cannot catch crashes inside native ARM driver code reached through the emulator *(verify)*.

Levers that cut fault volume:
- `VICTORY_PORT_DESCRIPTORS=1`: patched descriptor stores instead of scans (README.md:60; run.rs:193-205)
- `VICTORY_PORT_GUARD=1` and `VICTORY_PORT_JOURNAL=1` (lock contention)
- `VICTORY_GUARD_REST` and `VICTORY_GUARD_HOT`
- `VICTORY_WRITE_SITES`

### 5.3 Memory APIs under Wine
- Placeholders (`MEM_RESERVE_PLACEHOLDER`/`MEM_REPLACE_PLACEHOLDER`/`MEM_PRESERVE_PLACEHOLDER`), `MapViewOfFile3`, `UnmapViewOfFile2`, and `VirtualAlloc2` with `LowestStartingAddress` all need a **recent Wine** *(verify version)* (xmem.rs:20-24, 87-191, 1731-1782).
- The code already detects Wine (`wine_get_version`, xmem.rs:37-48). On Wine it commits sections whole and skips per-view commits (xmem.rs:662-666, 1784-1788). Someone has run it on Wine or Proton before; see also the Proton WARP note at host.rs:1136 and the Wine `MEM_FREE` note at list.rs:1067-1069.
- **`GetWriteWatch` on Wine** is implemented with page protection and SIGSEGV *(verify)*. On Windows each call costs per page written (watch.rs:896-903).
- `NtQueryVirtualMemory(MemoryRegionInformationEx=7)` is used to recognise placeholders (watch.rs:2040-2076). If Wine lacks that class, it fails gracefully (treated as not a placeholder).
- `K32QueryWorkingSetEx` is used for page residency (texture.rs:1700-1740; copystat.rs:621-640). Wine reads `/proc/self/pagemap` for it *(verify)*.
- `VirtualQuery` walks were removed where costly (`VICTORY_COPY_ASK`, `GUARD_ASK`, `COMMITTED_QUERY` default off).
- **Keep `VICTORY_SAFE_COPY=1`.** With it off, `ReadProcessMemory`/`NtWriteVirtualMemory` go through wineserver (host.rs:8990-9056) *(verify)*.
- Address space: title memory must be below 2^40 (xmem.rs:71-85). Android kernels often give 39-bit user VA (512 GiB), which fits, but the 2^40 "console vs host" split in copystat.rs:675 is diagnostic only. Wine needs 4 KiB pages; most Android devices are fine *(verify)*.

### 5.4 Threads, affinity, priorities, timers
Threads the layer starts, with the 8-core values:
| Threads | Default on an 8-core device | Where |
|---|---|---|
| List translation (`VICTORY_THIN`) | **8** | list/thin.rs:308 |
| Under-writes (`VICTORY_UNDER_THREADS`) | 6 | land.rs:336 |
| Views/records (`VICTORY_VIEW_THREADS`) | 4/6 | land.rs:351 |
| Landing (`VICTORY_LAND_THREADS`) | n/4 clamped 1-4 | land.rs:54-56 |
| Wide jobs | n/4 clamped 2-6 | shadow.rs:1509 |
| Pipeline workers | 2/3 of cores, clamped 2-16 (5), a quarter for slow ones | pipeline/make.rs:519-527, 641-646 |
| DirectStorage workers | = cores | dstorage.rs:325, 631 |
| Page mappers (`VICTORY_MAP_THREADS`) | 8, or 16 for `auto` | xmem.rs:1399-1441 |
| Submit thread, relay, heap-sync, meter, awake | | queue/behind.rs:760-770; host.rs:9237 |

Together with the title's own threads, 8 phone cores are heavily oversubscribed. Shrink the pools (2.4).

Affinity and priority calls:
- CPU sets: `SetProcessDefaultCpuSets`, `SetThreadSelectedCpuSets` with efficiency and LLC classes (cores.rs:1-30, 70-110, 169-225). `VICTORY_FAST_CORES=0` turns this off. Wine support for these is partial *(verify)*.
- The process runs `ABOVE_NORMAL` (runtime.rs:281-290). The title's lowest priorities are lifted (kernel.rs:410-435). Stream and pipeline threads have their own priorities (xmem.rs:1065-1082; make.rs:680-688).

Timers:
- `timeBeginPeriod(1)` and power-throttling opt-out (runtime.rs:238-271).
- The frame clock uses `thread::sleep` (frame.rs:178-192). GPU timestamps come from QPC (queue.rs:893-905).

### 5.5 NTDLL and undocumented APIs
- `NtWriteVirtualMemory` (host.rs:9005-9027)
- `NtQueryVirtualMemory` class 7 (watch.rs:2040-2076)
- `NtQueryInformationThread` (timeline/report.rs:24-33)
- `RtlLookupFunctionEntry`/`RtlVirtualUnwind`/`RtlCaptureStackBackTrace` (crash.rs)
- TEB `gs:[0x58]` TLS array reads (loader/tls.rs:181; threads.rs:317)
- Imports also include `NtCreateNamedPipeFile`, `NtOpenFile`, `NtReadFile`, `NtWriteFile` (Rust std and audio)

### 5.6 D3D12 features (required, optional, refusals)
**Required:**
- FL 12_0 (emit/host.rs:115-117).
- **SM 6.6** (emit/host.rs:147-149, 206-208).
- **Mesh shaders**: otherwise "the host GPU has no mesh shaders" and every mesh pipeline is refused (host.rs:4166-4198; pipeline/host.rs:449-451). That is about 8.8k world programs (docs/README-fxceless.md:225). vkd3d-proton needs `VK_EXT_mesh_shader` *(verify on Adreno)*.
- **Directly indexed heap root signatures** (pipeline/host.rs:1024-1046; host.rs:1088-1100).
- View heaps ≥1,000,000. PORTABLE is assumed and never probed (descriptor/host.rs:1574-1585).
- `ID3D12Device2` pipeline streams (pipeline/host.rs:863).
- `ID3D12GraphicsCommandList6` (`DispatchMesh`) (draw.rs:3274).
- Single-argument command signatures only (indirect.rs:826, 2694, 2881, 2956; draw.rs:4257). Creation is `.unwrap()`, so a refusal panics.
- CUSTOM WRITE_BACK/L0 UAV buffers (host.rs:10113-10168).
- READBACK/UPLOAD heaps.
- `ResourceBindingTier` is never queried; tier 3 is implied.

**Optional, queried with a fallback:**
- Enhanced barriers, OPTIONS12 (host/place.rs:170-200)
- GPU upload heap, OPTIONS16 (host.rs:10176-10200)
- Aniso with point mip, OPTIONS19 (pipeline/host.rs:460-471)
- Depth bounds, OPTIONS2 (host.rs:4202-4222)
- Tiled tier (tiles.rs:87-96)
- `OpenExistingHeapFromAddress(1)`/`OpenExistingHeapFromFileMapping` (inplace.rs:240-242)
- `SetBackgroundProcessingMode` (host.rs:1025-1045)
- Format support queries (resource.rs:288-300)

**DRED** (diagnostics only): `D3D12GetDebugInterface(ID3D12DeviceRemovedExtendedDataSettings)`. Absent under vkd3d-proton, so the code only logs a warning (host.rs:988-1006).

**`CheckFeatureSupport` refusals:** an unknown OPTIONSxx is treated as unsupported (pipeline/host.rs:461-463).

Raytracing uses no DXR; the ray tests are emulated in DXIL (docs/README-fxceless.md:137).

### 5.7 Wave size
- Host waves come from `WaveLaneCountMin`/`WaveLaneCountMax` (host.rs:1044-1056).
- Console wave32 compute programs with cross-lane code get **`WaveSize(32)`**. Wave64 programs keep `WaveSize(64)` unless the host is exactly 32 (lower.rs:1841-1955).
- There is **no handling of hosts whose minimum wave is above 32**. `runs_wave32` exists only for tests (emit/host.rs:239-252).
- Adreno runs 64/128-lane waves *(verify the `WaveLaneCountMin`/`Max` vkd3d-proton reports)*. Expected results: refused `WaveSize(32)` pipelines, and possibly wrong lane-mask code in pixel and vertex shaders at 128 lanes.
- `host_max_wave` is part of the shader key (section 3.4).

### 5.8 AMD vendor branches
- Indirect dispatches above 65,535 groups only on AMD (indirect.rs:275-293). Elsewhere they are cut, which gives the "blocky patches" bug (findings.md:61).
- RDNA float forms (host.rs:1053-1055; emit/host.rs:228-235; `VICTORY_RDNA_FLOAT` at emit/mod.rs:243).
- The title is told its console GPU is AMD (dxgi.rs:142-160). That is console-side and fine.
- The address book decodes AMD descriptors (diagnostics only, book.rs:19-20).
- Do not spoof the vendor ID in DXVK.

### 5.9 The title's watchdog
- The title ends itself if its main loop stalls for about **30 s**: first-frame pipeline builds did that (pipeline/make.rs:1-21; run.rs:365-370), and recording a frame does too (README.md:84).
- How the layer avoids it:
  - a per-frame pipeline wait budget of 500 ms (`VICTORY_PIPELINE_WAIT_MS`, make.rs:360-370)
  - screen passes waited up to 10 s (`VICTORY_SCREEN_WAIT_MS`, make.rs:372-381)
  - slow pipelines limited (make.rs:515-527)
- **Relaxing it:**
  - Pre-translate (3.4) and `warm --used` on the device.
  - Lower `VICTORY_SCREEN_WAIT_MS` (for example 3000-5000) and `VICTORY_PIPELINE_WAIT_MS` (100-200) so no single frame approaches 30 s.
  - As a last resort, use a diagnostics build with `VICTORY_POKE=<rva>:<byte>` to keep poking the title's tick flag (run.rs:365-391). **The rva is not in the repo.**
- Game time also stops tracking real time below 15 fps: the simulation step is at most 1/15 s (loader/frame_rate.rs:25-30).
- `VICTORY_GPU_LOAD_MS` fakes the title's GPU timestamps (queue.rs:864-880). The title's dynamic-resolution logic might react to it *(untested)*.

### 5.10 Other emulator and Android gotchas
- `max_map_count` (4.1).
- The flash-backed anonmap file (4.1).
- `d3dcompiler_47` (1.4).
- An emulated wineserver. The title's memcpy, memmove and memset are optionally rebound to the layer's (`VICTORY_COPY_BESIDE`, titlewrite.rs:60-110).
- `VICTORY_CARD_AWAKE=1` from play.ps1 runs a busy compute loop to keep GPU clocks high. Turn it off on a phone (host/awake.rs:1-13, 66-72).

---

## 6. Every `VICTORY_*` switch
Default notation:
- "on" means on unless `=0`.
- "off" means off unless `=1` (some take any value other than `0`, crate `switch::on`, switch.rs:5-16).
- **D** means read only in `diagnostics` builds.
- Tags: **[M]** lowers memory, **[C]** lowers CPU or GPU cost or threads.

Sites are the first or main read site (crate prefix `victory-` omitted).

### 6.1 Paths, config, launch and run control
| Switch | Default | Effect | Site |
|---|---|---|---|
| VICTORY_CONFIG | `victory.toml` in the current directory | Config file path | core/config.rs:124-131 |
| VICTORY_GAME_DIR / CACHE_DIR / DATA_DIR | file, then `%LOCALAPPDATA%\victory\{cache,data}` | Game, cache and save roots | core/config.rs:85-100 |
| VICTORY_FIDELITYFX_DIR | unset | Folder of the AMD FSR DLL | core/config.rs:99 |
| VICTORY_TEST_TITLES | [] | Extra titles for census and translate | core/config.rs:85 |
| VICTORY_LOG | info | Log filter (debug/trace need D) | core/logging.rs:21 |
| VICTORY_SKIP_CPU_CHECK | off | Skip the AVX2 pre-check | apps/run.rs:12 |
| VICTORY_FSR_4K | unset | quality/balanced/performance: FSR to 4K (Series X, AMD DLL) | apps/fsr_4k.rs:18 |
| VICTORY_DISPLAY_MODE | 3840x2160 | Display size the console reports | gpu/dxgi.rs:238 |
| VICTORY_OUTPUT | unset | **[M][C]** Title output size: 1280x720 / 1664x936 / 1920x1080 / 2560x1440 / 3840x2160 | loader/resolution.rs:49 |
| VICTORY_RENDER_SCALE | unset (2/3) | Own upscaler scale 0.5-1 (Series X) | loader/resolution.rs:69 |
| VICTORY_FFX_SCALE | unset | FidelityFX scale (Series S); crashed at 0.5 | loader/resolution.rs:84 |
| VICTORY_UPSCALER | unset | 6 = own, 7 = FidelityFX | loader/resolution.rs:94 |
| VICTORY_FRAME_INTERVAL_MS | unset | Frame clock interval; also patches the title's rate | gpu/frame.rs:39; loader/frame_rate.rs:48 |
| VICTORY_TITLE_FPS | follows the interval | Rate given to the title, or `off` | apps/run.rs:213 |
| VICTORY_LATE_WAITS | off | Old behaviour: sleep to the next tick | gpu/frame.rs:178 |
| VICTORY_WINDOW_MAX | unset | Cap the window size (scaling only) | hle/lifecycle.rs:182 |
| VICTORY_KBM_GTA / MOUSE_SENS / MOUSE_INVERT_Y | off / 1.0 / off | Keyboard and mouse mapping | hle/gameinput.rs:143-165 |
| VICTORY_ONE_PAD | on | One always-present pad fed by keyboard and pads | hle/gameinput.rs:340 |
| VICTORY_KEYS | unset | D: scripted key presses | hle/gameinput.rs:1598 |
| VICTORY_PROCESS_PRIORITY | above normal | `normal`/`0`: leave the process priority alone | hle/runtime.rs:284 |
| VICTORY_TITLE_PRIORITIES | lift lowest to below-normal | `0`: priorities as the title sets them | hle/kernel.rs:431 |
| VICTORY_EFFICIENCY_MODE | off | `1`: allow Windows efficiency mode | hle/runtime.rs:251 |
| VICTORY_STREAM_PRIORITY | on | Lift the streaming thread above normal | hle/xmem.rs:1072 |
| VICTORY_DSTORAGE_IO | handles | one/handles/overlapped/direct file reads | hle/dstorage.rs:300 |
| VICTORY_DSTORAGE_HALF | off | Submit queues when half full | hle/dstorage.rs:1304 |
| VICTORY_DSTORAGE_RETRIES | 12 | Retries of failed page-destination reads | hle/dstorage.rs:1666 |
| VICTORY_DSTORAGE_STAGING_MB | 0 (title's 32 MiB) | **[M]** Staging floor; keep unset | hle/dstorage.rs:238 |
| VICTORY_DSTORAGE_LOG / TRACE | off / 0 | Streaming log and trace | hle/dstorage.rs:714,1056 |
| VICTORY_XMA_REFILL | off | Ended XMA voices resume | hle/audio.rs:570 |
| VICTORY_XMA_DUMP / AUDIO_CAPTURE | unset | D: dump or record audio | hle/audio.rs:680; audio/capture.rs:69 |
| VICTORY_IMAGE_WATCH | unset | Watch image bytes | hle/image_watch.rs:51 |
| VICTORY_WATCH / POKE / CRASH_SAVE / TIMER_LOG | unset | D: watch u32s, **poke bytes (watchdog)**, save memory on crash, log timers | apps/run.rs:281-391 |
| VICTORY_STACKS / PROFILE | unset | D: stack dumps, sampling profiler | loader/stacks.rs:27; profile.rs:107 |
| VICTORY_UNWIND_CHECKS | on | Checked stack walk in crash reports | loader/crash.rs:673 |
| VICTORY_CLZERO_ASK | off | Query memory at every emulated `clzero` (slow) | loader/console_insn.rs:28 |
| VICTORY_PATCH_WAITS | on | **[C]** Patch `monitorx`/`mwaitx` after the first fault | loader/console_insn.rs:57 |
| VICTORY_PATCH_CLZERO | on | **[C]** Patch `clzero` loops after the first fault | loader/console_insn.rs:76 |
| VICTORY_WRITE_SITES | unset | **[C]** File of title store sites to make "look first" (AVX2 stubs) | loader/write_sites.rs:288; gpu/titlewrite.rs:274 |
| VICTORY_COPY_BESIDE / STORE_BESIDE | off | Title memcpy/memset and stores routed beside the guards | gpu/titlewrite.rs:70,78 |
| VICTORY_SAME_RECORDS | on | Skip descriptor-record copies that change nothing | gpu/titlewrite.rs:185 |

### 6.2 Title memory, write tracking and guards
| Switch | Default | Effect | Site |
|---|---|---|---|
| VICTORY_SECTION_WINDOW | on | Keep one whole-section view for DirectStorage writes (aliasing) | hle/xmem.rs:418 |
| VICTORY_MAP_LEAN | on | **[C]** No redundant placeholder splits or commits | hle/xmem.rs:1058 |
| VICTORY_MAP_THREADS | 8 (`auto`: 1-16) | Threads mapping pages side by side; play.ps1 uses 1 | hle/xmem.rs:1418-1441 |
| VICTORY_STREAM_NOTICE | on | The runtime tells the GPU side about DirectStorage page writes | hle/xmem.rs:607 |
| VICTORY_PAGE_WRITES | guards (bit 1) | What to do with writes the guards miss (0/1/slots/all) | gpu/watch.rs:3298 |
| VICTORY_PORT_CONSTANTS | off | **[M][C]** Port 1: the 174 MB constants heap read in place (needs `OpenExistingHeapFromAddress1`) | gpu/port.rs:78; hle/xmem.rs:1088 |
| VICTORY_PORT_DESCRIPTORS | off | **[C]** Port 2: patched descriptor stores report their slots | gpu/port_descriptors.rs:44 |
| VICTORY_PORT_DESCRIPTORS_CHECK / EVERY | 16 pages / 8 frames | Port 2 fallback scan | gpu/port_descriptors.rs:231-238 |
| VICTORY_PORT_GUARD | off | **[C]** Port 6: shared guard lock, claims per 64 KiB | gpu/watch.rs:1495 |
| VICTORY_PORT_GUARD_PLAN | on | Port 6 planning on side threads | gpu/watch.rs:1521 |
| VICTORY_PORT_JOURNAL | off | **[C]** Port 7: journal in 64 locked parts | gpu/watch.rs:465; port_journal.rs:131 |
| VICTORY_PAGE_PARTS / TAKE_PARTS | on / on | **[C]** Copy only the written 4 KiB parts of 64 KiB pages | gpu/watch.rs:54,1416 |
| VICTORY_ASK_ONCE | on | **[C]** One write-watch query per submission | gpu/watch.rs:1032 |
| VICTORY_ASK_NORESET / ASK_SPREAD | off / off | Query variants | gpu/watch.rs:634,663 |
| VICTORY_ASK_EARLY | off | ms between pre-queries by a side thread | gpu/watch.rs:903 |
| VICTORY_LIGHT_REFRESH | on | **[C]** Skip refreshes of unchanged view memory | gpu/watch.rs:1455 |
| VICTORY_KNOWN_HOLES | on | **[C]** Remember placeholders, no re-query | gpu/watch.rs:2030 |
| VICTORY_GUARD_ASK | off | `1`: query before guarding (slow) | gpu/watch.rs:2701 |
| VICTORY_GUARD_HOLES | on | A range starting in a hole still counts as a view | gpu/watch.rs:2924 |
| VICTORY_GUARD_REST | 3000 µs | **[C]** Leave a just-written block open that long | gpu/watch.rs:2302 |
| VICTORY_GUARD_HOT | off | **[C]** Back-off for blocks written repeatedly (ms cap) | gpu/watch.rs:2371 |
| VICTORY_OPEN_ONE_VIEW | on | **[C]** A fault opens only the view written | gpu/watch.rs:2280 |
| VICTORY_VIEW_GUARD | on | Guard all views of a page together | gpu/watch.rs:2971 |
| VICTORY_SAFE_COPY | on | Copies done by the layer with fault recovery (**keep on under Wine**) | gpu/safecopy.rs:383 |
| VICTORY_DIRECT_WRITES | on | `NtWriteVirtualMemory` instead of `WriteProcessMemory` (only when SAFE_COPY=0) | gpu/host.rs:9027 |
| VICTORY_COPY_ASK | off | `VirtualQuery` before each copy (slow) | gpu/host.rs:8836 |
| VICTORY_COMMITTED_QUERY | off | `VirtualQuery` for committed checks (slow) | gpu/texture.rs:1695 |
| VICTORY_MAPPED_BY_VIEWS / BY_PAGE | on / off | Texture residency from the runtime's view table | gpu/texture.rs:1780-1790 |
| VICTORY_UNWATCHED_FRAMES | 1 | Refresh interval for unwatched memory | gpu/draw.rs:974 |
| VICTORY_REFRESH_CHECK | off | Diagnostic stale-copy check | gpu/shadow.rs:4076 |

### 6.3 Host copies, relay, landing and submission
| Switch | Default | Effect | Site |
|---|---|---|---|
| VICTORY_CARD_BUFFERS | on | **[M] (UMA)** Big buffer copies also on the card (+staging +twin); `0` keeps one copy | gpu/shadow.rs:166 |
| VICTORY_CARD_BUFFERS_MIN_MB / _MB / _MIN_KB | by VRAM budget (≤12 GiB: 16/512) | **[M]** Size threshold and cap of card copies | gpu/shadow.rs:216-246 |
| VICTORY_CARD_ALL | off | Every buffer two-sided | gpu/shadow.rs:391 |
| VICTORY_CARD_ROOM_FOR_BUFFERS | on | Reserve budget for card copies | gpu/shadow.rs:298 |
| VICTORY_CARD_WINDOWS_MB | 0 | Windows on the card (more copies) | gpu/shadow.rs:473 |
| VICTORY_WINDOWS_BAR_MB | 0 | Windows in GPU-upload heap memory (one copy) | gpu/shadow.rs:511 |
| VICTORY_WINDOWS_OWN | off | Two-sided windows (+3.3 GB) | gpu/shadow.rs:549 |
| VICTORY_WINDOW_KB | 4096 | **[M]** Window grid (64-4096 KiB) | gpu/shadow.rs:5343 |
| VICTORY_WINDOW_TAILS | off | **[M]** Windows start at the ask (with KB < 4096) | gpu/shadow.rs:5382 |
| VICTORY_WINDOW_BUDGET_MB | unset | **[M]** Cap loose window copies (Watch/High RAM bands) | gpu/shadow.rs:2955 |
| VICTORY_MEMORY_CARD_MB | 4096 | **[M]** Cap card copies of by-address arenas | gpu/shadow.rs:5487 |
| VICTORY_CARD_HASH_LEN | on | Hash only a buffer's own bytes | gpu/shadow.rs:4537 |
| VICTORY_CARD_REHASH_RUNS | off (play: 1) | **[C]** Rehash touching pieces in runs | gpu/host.rs:2320 |
| VICTORY_SNAPSHOT_POOL | 1024 | **[M]** Snapshot buffers kept (512 MiB cap) | gpu/shadow.rs:1310 |
| VICTORY_KEEP_SNAPSHOTS / _MB | off / 256 | [C] at +MB: keep snapshots between submissions | gpu/shadow.rs:2684-2695 |
| VICTORY_EXACT_BACK | on | Write back only changed runs | gpu/shadow.rs:2132 |
| VICTORY_WIDE_BACK | on | Copy-back on several threads | gpu/shadow.rs:1476 |
| VICTORY_WIDE_SPIN | 0 | µs to spin awake | gpu/shadow.rs:1495 |
| VICTORY_WIDE_REFRESH | auto (≥4 CPUs) | Refreshes on several threads | gpu/host.rs:7947 |
| VICTORY_WIDE_FILLS / WIDE_TEXTURES | on / on | Fills and texture refreshes on several threads | gpu/host.rs:8378,8396 |
| VICTORY_WIDE_MERGE | off | Merge card writes on several threads | gpu/host.rs:2339 |
| VICTORY_REFRESH_AHEAD / REFRESH_FRONT | on / off | Refresh written copies together, ahead | gpu/host.rs:8019,8038 |
| VICTORY_UNDER_WIDE / UNDER_FUSED / UNDER_WORDS | on / on / on | Title bytes under shader writes: threads, fused, words | gpu/shadow.rs:2221-2292; host/send.rs:60 |
| VICTORY_UNDER_THREADS | 6 | **[C]** Threads for that | gpu/land.rs:336 |
| VICTORY_RELAY | stage 2 | Relay thread lands GPU results (`1`/`2`/other = off) | gpu/shadow.rs:945 |
| VICTORY_RELAY_COPY | off (play: 1) | Relay fetches on the copy queue | gpu/host.rs:2676 |
| VICTORY_LATE_WAIT | 3 with relay | Submit ahead of waiting (0-3); GPU_TIMING forces 0 | gpu/host.rs:2555 |
| VICTORY_LATE_WAIT_LISTS | 256 | **[M]** Host lists in flight before settling | gpu/host.rs:2781 |
| VICTORY_LATE_WAIT_WRITES | on | Bottom-of-pipe writes may fly | gpu/host.rs:2791 |
| VICTORY_LAND / LAND_BESIDE / LAND_ANYTIME / LAND_TAKEN | on | Landing shader writes beside the guards | gpu/land.rs:46-62,475,511 |
| VICTORY_LAND_ECHO | on | **[C]** Don't resend what a landing put | gpu/shadow.rs:2069 |
| VICTORY_LAND_SKIP | off | Skip pieces already held | gpu/land.rs:69 |
| VICTORY_LAND_THREADS | n/4 (1-4) | **[C]** Landing threads | gpu/land.rs:54 |
| VICTORY_VIEW_THREADS | 4 (records 6) | **[C]** Descriptor-making threads | gpu/land.rs:351 |
| VICTORY_FETCH_CHECK | off | Hash-check torn pieces (AVX2) | gpu/host/torn.rs:35 |
| VICTORY_SEND_OWN | on | Send what was prepared, not later bytes | gpu/host/send.rs:27 |
| VICTORY_SEND_CHANGED | off | Send changed dwords only (broke rendering) | gpu/shadow.rs:2112 |
| VICTORY_SEND_BAR | off | Card copies via BAR (CPU cost) | gpu/host/send.rs:135 |
| VICTORY_CARD_STEPS | off (play: 2) | Fills and copies done on the card | gpu/host/card_steps.rs:79 |
| VICTORY_CARD_SPANS | off | Card span pass | gpu/host/spans.rs:69 |
| VICTORY_PLACED_ORDER / PLACED_READERS | off / reduced | Ordering of in-place copies | gpu/host/card_steps.rs:99; host/place.rs:119 |
| VICTORY_COPIES_IN_PLACE | on | Title buffer copies done at their list position | gpu/host/place.rs:43 |
| VICTORY_JOIN_COPIES | off (play: 1) | **[C]** Merge consecutive title copies | gpu/host.rs:3987 |
| VICTORY_JOIN_PARTS / JOIN_LISTS | 1 / 48 | Parts and lists joined per host submit (play: 8) | gpu/host.rs:3288 |
| VICTORY_JOIN_BARRIERS | off | Join barrier calls | gpu/host/rec.rs:24 |
| VICTORY_ASYNC_SUBMIT | off (on with THIN) | Submissions prepared by a thread of the layer | gpu/queue/behind.rs:740 |
| VICTORY_THIN | off (play: 1) | List calls recorded, translated by worker threads | gpu/list/thin.rs:58 |
| VICTORY_THIN_THREADS | 8 | **[C]** Those workers | gpu/list/thin.rs:308 |
| VICTORY_SUBMIT_DEPTH / SUBMIT_FRAMES | 64 / 1 | **[M]** Submissions and presents queued | gpu/queue/behind.rs:714-722 |
| VICTORY_QUEUE_WAIT / SPLIT_WAITS / CUT_WAITS / WAIT_FORCE | on | Fence and wait semantics of queues | gpu/queue.rs:75-123 |
| VICTORY_CUT_WRITES / WAIT_ASK | off / off | List-cut experiments | gpu/list.rs:2009,2212 |
| VICTORY_LIST_POOL | on | Reuse host lists (up to 512 idle) | gpu/list.rs:249 |
| VICTORY_SCRATCH_POOL | on | **[M]** Share scratch chunks | gpu/host.rs:2042 |
| VICTORY_LAZY_PRELUDE | on | **[M]** Make a list's prelude only when needed | gpu/host.rs:1401 |
| VICTORY_BURY_LAG | 64 (16 limited) | Submissions to wait before freeing | gpu/host.rs:613 |
| VICTORY_KEEP_FREED | on | **[M]** `0`: give back GPU memory, spare scratch 1 GiB to 128 MiB, short RAM caches | gpu/host.rs:391 |
| VICTORY_WAIT_RESIDENT | on | Wait for `MakeResident` | gpu/host.rs:236 |
| VICTORY_DECLARE_ONCE | on | Declare GPU writes once | gpu/host.rs:4011 |
| VICTORY_FILL_TITLE | off | Fills without waiting for flights (1/2) | gpu/host.rs:2989 |
| VICTORY_HEAP_PASS_ASIDE | on | Heap pass on a side thread | gpu/host/aside.rs:47 |
| VICTORY_UP_QUEUE | off | Uploads on a copy queue | gpu/host/upq.rs:37 |
| VICTORY_UPLOAD_AHEAD | off (play: 1) | Textures sent ahead on the copy queue | gpu/texture/ahead.rs:42 |
| VICTORY_UPLOAD_LOW | on | Upload memory from low, write-watched arenas | gpu/upload.rs:42 |
| VICTORY_INPLACE / INPLACE_MB | 0 / 4096 | **[M]** Title memory used in place (1 windows, 2 also buffers) | gpu/inplace.rs:89-97 |
| VICTORY_INPLACE_PROBE / _MB / SWEEP | 0 / 64 / on | Probe and census for in-place | gpu/inplace.rs:62,1280; host.rs:543 |
| VICTORY_CARD_AWAKE | off (play: 1) | **[C/power]** Busy GPU loop to keep clocks up; `turns` alternates | gpu/host/awake.rs:66 |
| VICTORY_TRAIL | on | Keep a trail of entries (crash context) | gpu/host.rs:654 |
| VICTORY_METER_THREAD | on | Meter lines off the present thread | gpu/host.rs:9237 |
| VICTORY_PANEL | off | On-screen panel (F3) | gpu/host/panel.rs:58 |
| VICTORY_FAST_CORES | 2 | **[C]** CPU-set pinning stage (0 none) | gpu/cores.rs:225 |
| VICTORY_LANE_CORE | off | Submit thread owns a core | gpu/cores.rs:169 |
| VICTORY_CACHE_CORES | on | Large-LLC cores count as fast | gpu/cores.rs:106 |
| VICTORY_RESIDENCY / RESIDENCY_LIMITED | off / off | **[M]** RAM and commit admission (limited: small-PC budgets) | gpu/residency.rs:22,119 |
| VICTORY_GPU_LOAD_MS | 0 | Fake GPU time in the title's timestamps | gpu/queue.rs:874 |
| VICTORY_ALIAS_COPY | on | Alias texture copies for reinterpretation views | gpu/resource.rs:1510 |

### 6.4 Textures and descriptors
| Switch | Default | Effect | Site |
|---|---|---|---|
| VICTORY_TEXTURE_MAX | 1024 (adaptive 512/256) | **[M]** Max texture side (0 uncapped) | gpu/resource.rs:1306 |
| VICTORY_TEXTURE_BUDGET_MB | unset | **[M]** Byte cap on indexed-texture copies | gpu/resource.rs:1779 |
| VICTORY_TEXTURE_ROOM_PERCENT | 90 | **[M]** Budget share for textures (50-97) | gpu/resource.rs:1866 |
| VICTORY_CARD_ROOM_FOR_TARGETS_MB | 3072 | Room held for render targets | gpu/resource.rs:1827 |
| VICTORY_TEXTURE_KEEP | on | **[M]** Idle textures kept up to 600 s with room | gpu/host.rs:195 |
| VICTORY_TEXTURE_SWEEP | on | Free unreferenced host textures | gpu/resource.rs:2118 |
| VICTORY_LAZY_TEXTURES | on | **[M]** Host copies made on first use | gpu/resource.rs:1576 |
| VICTORY_HELD_LEVELS | on | **[M]** Copy only levels the views show | gpu/resource.rs:1254 |
| VICTORY_LEVELS_ON_DEMAND / LEVELS_MIN_KB | off / 1 MB | **[M]** Tiled textures, only held levels (tier 2) | gpu/tiles.rs:81,120 |
| VICTORY_RIPE_BLOCKS | 12 | **[M]** 64 MiB texture blocks made ahead | gpu/pool.rs:106 |
| VICTORY_POOL_SMALL | off | Small textures at 4 KiB offsets | gpu/pool.rs:485 |
| VICTORY_TEXTURE_POOL | on | Delay reuse of freed pieces | gpu/pool.rs:89 |
| VICTORY_TEXTURE_STAGE_MB | 96-384 by budget | **[M]** Staging bytes per frame | gpu/draw.rs:2274 |
| VICTORY_TEXTURE_STAGE_MS | 250 | Time per texture pass | gpu/draw.rs:2380 |
| VICTORY_TEXTURE_CATCHUP | on | 3× budget while a backlog drains | gpu/draw.rs:2386 |
| VICTORY_EARLY_TEXTURES_MS / BAKE_TEXTURES_MS | 12 / 1500 | Indexed-texture pass time early and before bakes | gpu/draw.rs:182 |
| VICTORY_BAKE_EXACT | on | Bakes see current memory | gpu/draw.rs:198 |
| VICTORY_HEAP_TEXTURES | on | Upload textures picked by index | gpu/draw.rs:2266 |
| VICTORY_HEAP_RECHECK / RECHECK_SOON / HEAP_SPREAD | on | Re-look policies | gpu/draw.rs:206,595,770 |
| VICTORY_FULL_CARD_PASS / REUPLOAD_WHEN_FULL | on / on | Behaviour with the card full | gpu/draw.rs:755-763 |
| VICTORY_SWEEP_PER_HEAP | off | Heap pass per view heap | gpu/draw.rs:609 |
| VICTORY_TEXTURE_NO_WAIT | off (play: 1) | **[C]** Texture refresh does not wait for remaps | gpu/texture.rs:369 |
| VICTORY_TEXTURE_FILL / ONCE / SAME / GUARD / HOT | on | Staging fill, one-shot, same-bytes skip, guard, hot rehash | gpu/texture.rs:126-1618 |
| VICTORY_TEXTURE_COPY | off | Kernel copy for textures (slow) | gpu/texture.rs:451 |
| VICTORY_TEXTURE_LOOK_MS | about 4 s | Back-off for absent memory | gpu/draw.rs:4672 |
| VICTORY_TEXTURE_AWAY_MS | 3000 | Unmapped textures freed after | gpu/descriptor/host.rs:2284 |
| VICTORY_TEXTURE_BACK | 4 kinds | Shader-written textures copied back for CPU readers (boats float) | gpu/texback.rs:34 |
| VICTORY_TEXTURE_STORE | off | Disk texture store (keeps ≤4 GiB in RAM) | gpu/texstore.rs:92 |
| VICTORY_COPY_OVER_TITLE | zeros | First copy into a title texture: zeros or title bytes | gpu/list.rs:1118 |
| VICTORY_READ_BACK | on | Small read-backs to title memory | gpu/list.rs:1211 |
| VICTORY_DEPTH_TWINS | on | Depth and stencil twins (`nodepth` variant) | gpu/resource.rs:469-556 |
| VICTORY_PLACED_FILLER | off | Keep filler words in the texture key | gpu/resource.rs:3144 |
| VICTORY_SHOW_AFTER | off (play: 1) | Show a new texture only after its upload ran | gpu/descriptor/host.rs:341 |
| VICTORY_SHOW_NEW_LATER | on | Same, for slots made at once | gpu/descriptor/host.rs:357 |
| VICTORY_KEEP_SHOWN / KEEP_VIEWS | 1 / on | Keep the old view until the new one is made | gpu/descriptor/host.rs:4612-4688 |
| VICTORY_STALE_TEXTURES | start rule | When older views go stale (`0`, `overlap`) | gpu/descriptor/host.rs:879 |
| VICTORY_TABLED_TEXTURES | off | Keep tabled slots in the indexed queue | gpu/descriptor/host.rs:965 |
| VICTORY_HEAP_SYNC | on (left to draws) | `all`: mirror every record at once | gpu/descriptor.rs:170 |
| VICTORY_HEAP_SYNC_ASIDE / SYNC_IN_PLACE / SYNC_FINE | on / on / off | Record sync threading and shape | gpu/descriptor.rs:185,662,685 |
| VICTORY_HEAP_SYNC_EARLY | 4 ms | Early sync rounds | gpu/descriptor.rs:197 |
| VICTORY_VIEW_INLINE / VIEW_BYTES / VIEW_EXTENT / VIEW_COPY | on | View record handling | gpu/descriptor.rs:1140; descriptor/host.rs:1371-3704 |
| VICTORY_RAW_VIEWS | on (if 2^22 heaps) | Raw twins of buffer views | gpu/descriptor/host.rs:1541 |
| VICTORY_DYNAMIC_SLOTS | 2^20 | Most dynamic slots | gpu/descriptor/host.rs:1617 |
| VICTORY_LENT_HEAP | on | Lend the biggest heap to heap-less lists | gpu/descriptor.rs:833 |
| VICTORY_LIST_VIEWS / READY_ONCE / BIND_CACHE / QUICK_MIRROR / SPANS_QUICK / QUICK_FIND | on | **[C]** Descriptor caching shortcuts | gpu/descriptor/host.rs:257-6183; draw.rs:1175,4367; shadow.rs:5069 |
| VICTORY_SLOT_HOLDS | on | Slots hold their constant-buffer memory | gpu/descriptor/host.rs:3056 |
| VICTORY_ROOT_SRV_DIRECT | off | Root SRVs as root descriptors | gpu/pipeline/host.rs:355 |
| VICTORY_ROOT_VIEW_MB / ROOT_UAV_MB | unlimited | Cap root view extents | gpu/draw.rs:822,1841 |
| VICTORY_WRITE_SKIP | on | **[C]** Declare UAV writes only for storing shaders | gpu/draw.rs:241 |
| VICTORY_FALLBACK_HEAPS | off | Always bind one-slot heaps | gpu/host.rs:386 |
| VICTORY_PLANES | on | Compose the second presented plane (Series S) | gpu/compose.rs:43 |

### 6.5 Indirect, pipelines and shaders
| Switch | Default | Effect | Site |
|---|---|---|---|
| VICTORY_INDIRECT_BATCH | 1 (play: 2) | Clamp indirect records in batches | gpu/draw.rs:340 |
| VICTORY_INDIRECT_WINDOW | off (play: 1) | Clamp per window of records | gpu/draw.rs:308 |
| VICTORY_INDIRECT_REST | on | A record that overflows takes the rest of the budget | gpu/indirect.rs:303 |
| VICTORY_INDIRECT_WIDE | on (AMD only) | Over 65,535 groups in x | gpu/indirect.rs:280 |
| VICTORY_INDIRECT_CARD_BUDGET | on | Budget in card memory | gpu/host.rs:1914 |
| VICTORY_THREAD_DIMENSIONS | on | Thread-count dispatch flag | gpu/draw.rs:4204 |
| VICTORY_PICKED_WRITES / PICKED_MB | 0 / 32 | Writes through picked views | gpu/picked.rs:60,76 |
| VICTORY_PIPELINE_WAIT_MS | 500 | **Watchdog**: per-frame pipeline wait budget | gpu/pipeline/make.rs:364 |
| VICTORY_SCREEN_WAIT_MS | 10000 | **Watchdog**: budget for screen passes | gpu/pipeline/make.rs:378 |
| VICTORY_PIPELINE_WAIT_SHARED | on | One budget for all threads | gpu/pipeline/make.rs:437 |
| VICTORY_PIPELINE_WORKERS | 2/3 cores (2-16) | **[C]** Pipeline compile workers | gpu/pipeline/make.rs:654 |
| VICTORY_PIPELINE_SLOW | a quarter | `0`: no limit on slow ones | gpu/pipeline/make.rs:522 |
| VICTORY_PIPELINE_LOWEST | on | Workers below the title's threads | gpu/pipeline/make.rs:682 |
| VICTORY_COMPILER_GUARD | on | Catch driver compiler crashes (VEH) | gpu/pipeline/make.rs:139 |
| VICTORY_PIPELINE_BOOK | off | Record pipelines for `warm` | gpu/pipeline/known.rs:47 |
| VICTORY_EARLY_ALL | off | Start every pipeline at creation | gpu/pipeline/library.rs:779 |
| VICTORY_LIBRARY_MAP / HANDLE / TRIM | on | Mapped pipeline library; **[M]** trim after 10 s idle | gpu/pipeline/library.rs:86-375 |
| VICTORY_LIBRARY_LOCK | off | One lock for library calls | gpu/pipeline/library.rs:432 |
| VICTORY_WARM_BAD | on | `0`: ignore `warm-bad.txt` | gpu/pipeline/known.rs:264 |
| VICTORY_WARM_SECONDS | unset | Time cap for `translate --warm` | apps/translate.rs:185 |
| VICTORY_SKIP_PIPELINES | unset | Drop draws whose pipeline has these hashes | gpu/pipeline.rs:506 |
| VICTORY_BVH_BUILDER | off | **Ray tracing** builder runs | gpu/pipeline.rs:341 |
| VICTORY_BVH_QUARANTINE / BVH_SIZES_WAIT / BVH_TRACE | off | RT experiments | gpu/pipeline.rs:315; memory.rs:819,1091 |
| VICTORY_BVH_FENCES / BVH_BOUNDS | on / on | RT translation forms (in the key) | shader/emit/mod.rs:192,201 |
| VICTORY_AMBIENT | off (play: 0.8) | Ambient stand-in without rays | gpu/ambient.rs:97 |
| VICTORY_AMBIENT_SETTLE / AIR / SHADE | 250,3 / 0 / off | Ambient tuning | gpu/ambient.rs:110-191 |
| VICTORY_LIGHT_PROBE / _LUX | off | Light-probe tool | gpu/lightprobe.rs:49-74 |
| VICTORY_HOST_WAVE / HOST_MAX_WAVE | device | Host wave width for offline translation (key) | apps/main.rs:233 |
| VICTORY_VIEW_LIMIT | device | Heap null slot for offline translation (overridden by a live device) | apps/main.rs:229 |
| VICTORY_HOST_RDNA / RDNA_FLOAT | auto / all bits on RDNA | RDNA float forms | apps/translate.rs:275; shader/emit/mod.rs:243 |
| VICTORY_SHADER_OPT | 63 | Bitcode clean-up passes (key) | shader/emit/mod.rs:223 |
| VICTORY_SHADER_LOOP_LIMIT | 2^20 | D: loop iteration cap (key) | shader/emit/mod.rs:145 |
| VICTORY_GROUP_SYNC | 2 (all wait) | Which group barriers wait (key) | shader/emit/mod.rs:180 |
| VICTORY_WAVE_WIDE | off | Wave64 form with barriers in branches (hung a card) | shader/emit/mod.rs:545 |
| VICTORY_WAVE_DEEP_SKIPS / WAVE_OWN_BITS / WAVE_LOCAL / LDS_FLAGS | on | Wave64 translation forms (key) | shader/emit/mod.rs:507-555; lower.rs:1511 |
| VICTORY_HELPER_OWN / FIRST_HALF | on | Pixel helper lanes, f16 pairs (key) | shader/emit/mod.rs:157; lower.rs:2079 |
| VICTORY_FIRSTLANE_OWN / F16_NEAREST / STRICT_JOINS / MESH_OUTPUT_STRICT | off | Translation variants (key) | shader/lower.rs:1498-13294 |
| VICTORY_PORT_CBV / PORT_CBV_PLACE | off / on | **[C]** Port 5: constant buffers read raw (key) | shader/emit/shader.rs:214; gpu/port_cbv.rs:46 |
| VICTORY_SHADER_KEY / SHADER_FRESH | version / off | Key by source; re-translate stale entries | gpu/shader_cache.rs:50-57 |
| VICTORY_SHADER_SAVE / EMIT_DUMP / FAIL_DUMP / DUMP_MATCH / TRANSLATE_ONLY / SHADER_CENSUS / PAIRS / WAVE_WHY / WAVE_DUMP / DESC_WHY / REF_PS / REF_VS | unset | Shader dump and debug tools | gpu/pipeline.rs:162; apps/translate.rs:254-735; shader/* |
| VICTORY_DXIL / PC_DXC / WARP | unset | Validator, dxc and WARP for tests and checks | shader/validator.rs:122; gpu/pipeline/host.rs:1128; shader/host.rs:173 |
| VICTORY_D3D12_ADAPTER | auto (high-performance SM 6.6) | Pick the adapter by index or name | shader/emit/host.rs:108 |
| VICTORY_D3D12_DEBUG / GBV / DRED / WARP | off | D: debug layer, GPU-based validation, DRED (`light`), WARP | gpu/host.rs:963-1012,1844 |
| VICTORY_D3D12_BACKGROUND | on | `0`: disable driver background recompiles | gpu/host.rs:1033 |
| VICTORY_GPU_TIMING | off | D: time each list (disables LATE_WAIT) | gpu/host.rs:1923 |
| VICTORY_MESH_TEST / SCISSOR_TEST / BARRIER_TEST | off | GPU experiments | gpu/draw.rs:491-500; copystat.rs:321 |

### 6.6 Diagnostics, recording and memory reporting
| Switch | Default | Effect | Site |
|---|---|---|---|
| VICTORY_MEMORY_MAP | every 60 lines (D) | Address-space walk; stalls memory calls | gpu/copystat.rs:609 |
| VICTORY_MEMORY_CATEGORIES | off | D: category line | gpu/copystat.rs:618 |
| VICTORY_CARD_ACCOUNTING | off | Card accounting line | gpu/draw.rs:2185 |
| VICTORY_COPY_MODE | guarded | D: plain/none copy experiments | gpu/copystat.rs:181 |
| VICTORY_RECORD / RECORD_AT / RECORD_FRAMES / RECORD_ALWAYS | off | D: frame capture (**about 9 GB, triggers the watchdog**) | gpu/replay/record.rs:61-67 |
| VICTORY_REPLAY_GBV / REPLAY_PEEK | off | Replay options | gpu/replay/play.rs:3461 |
| VICTORY_CAPTURE / CAPTURE_FRAMES / CAPTURE_WORLD / CAPTURE_WORLD_ALSO / DUMP_TARGETS | off | D: screenshots and render-target dumps | gpu/capture.rs:15-361 |
| VICTORY_TIMELINE / TIMELINE_AT / TIMELINE_FRAMES | off / 60 / 3 | Timeline trace | gpu/timeline/record.rs:467-474 |
| VICTORY_FAULT_BOOK / FAULT_BOOK_AT | off / 150,210,270 | Fault book dumps | gpu/faultbook.rs:87 |
| VICTORY_BOOK / SLOT_CHECK | on (with DRED) / off | D: GPU address book, slot check | gpu/book.rs:77-86 |
| VICTORY_POP_WATCH / POP_FOLDER / POP_ALL | off | D: pop-in watch | gpu/popwatch.rs:46-314 |
| VICTORY_LIST_SLOTS / WALLS_TRACE / UPCOPY_CHECK | off | Traces | gpu/draw.rs:4479; host.rs:4051; host/upcheck.rs:33 |
| VICTORY_AB | unset | D: toggle named switches during a run | gpu/ab.rs:26 |
| VICTORY_MEMORY_DUMP | unset | Dump memory-by-address | gpu/memory.rs:1197 |

Test, bench or internal only (no effect on a run):
- `VICTORY_A`, `VICTORY_B`, `VICTORY_NONE_SUCH`
- `VICTORY_BENCH_*` (`CS`, `FILE`, `HOLES`, `N`, `S`, `THREADS`, `WARP`), `VICTORY_BLOCK_WAY`
- `VICTORY_BCPACK_CASES`/`TABLES`, `VICTORY_XMA_REFERENCE`/`STREAMS`, `VICTORY_TILES_TEST_CARD`, `VICTORY_TEST_ROUNDS`
- `VICTORY_EXIT_CHILD`, `VICTORY_SAVE_CHILD`/`OP`/`STOP`, `VICTORY_TRAP_LOG`, `VICTORY_HOST_LOCK_CHILD`
- `VICTORY_RELAUNCHED_FROM`, `VICTORY_AUDIO_CAPTURE_OF`
- `VICTORY_DISPLAY_PROFILE_TEST_IMAGE`
- Build-time values, not run-time switches: `VICTORY_TRANSLATOR`, `VICTORY_SHADER_SOURCE_HASH`, `VICTORY_SHADER_SWITCHES`
