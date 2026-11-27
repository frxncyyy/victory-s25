# Android stack survey for a heavy x86-64 D3D12 (FL 12_2 / mesh shader) program on Galaxy S25 Ultra (Adreno 830)

Survey date: 2026-11-27. Target: Snapdragon 8 Elite (SM8750, Oryon CPU, no SVE), Adreno 830, Android 17 / One UI 9, 4K-page kernel, KernelSU root, 12 GB RAM.

Evidence labels used below:
- **[V]** verified directly from an official repo, release page, source file or API response (URL given).
- **[C]** stated by a community project (README / release notes / patch header) but not independently tested by me.
- **[R]** rumour or unverified claim (single user post, binary-strings analysis, press without primary source).

No game files or binaries were downloaded. Download URLs were checked with HTTP HEAD only (all returned 200 on 2026-11-27).

---

## 0. Executive summary

1. **Mesh shaders on Adreno 830 are only available through community-patched Turnip that *emulates* `VK_EXT_mesh_shader` with compute.** Upstream Mesa Turnip does not expose `VK_EXT_mesh_shader` (Mesa `docs/features.txt` lists only anv/lvp/nvk/radv/vn) [V]. The emulation patch was written by MaxsTechReview for WinNative (dated 2026-09-27) and is now carried in Banners-Turnip A8xx, StevenMXZ Turnip v40 and DroidDeck's Linux DD-Turnip [V/C]. Mesh draws force sysmem render passes, so they cost performance [C].
2. **Native FL 12_2 is not reachable on Turnip.** vkd3d-proton's FL 12_2 check needs ROVs (`VK_EXT_fragment_shader_interlock`), DXR 1.1 (ray-tracing pipelines), conservative raster tier 3, tiled resources tier 3, VRS tier 2, mesh shader tier 1 and sampler feedback [V, source]. Turnip has no fragment_shader_interlock and no ray_tracing_pipeline [V], so the natively reported level stays below 12_1. You must spoof with `VKD3D_FEATURE_LEVEL=12_2`. That only changes what the game is told, and DXR calls will still fail if the program actually uses ray tracing.
3. **SM 6.6, ResourceBindingTier 3, 64-bit atomics and wave ops look feasible on Turnip.** vkd3d-proton hardcodes `ResourceBindingTier = TIER_3` [V]. SM 6.6 needs compute derivatives, `shaderBufferInt64Atomics`, int8 and required-subgroup-size for compute [V, source]. Turnip has compute derivatives, subgroup_size_control, maximal reconvergence and quad control. Its int64 atomics are listed as `tu/a740+` [V]. Whether the a740+ gate also covers gen8/A830 is not confirmed. `WaveSize(32)` shaders need the A8xx "half-wave subgroup" patch [C].
4. **CPU side: FEX (ARM64EC under Proton/Wine) is where the ecosystem moved in 2026.** GameNative, Winlator-Ludashi, WinNative, Bannerlator/WinHub, DroidDeck and Valve's own Steam Frame work all use it. Box64 v0.4.4 is still maintained and exposes AVX2 by default on ARM64. I found **no rigorous Box64-vs-FEX benchmark on the 8 Elite**. The FEX preference rests on architecture (see §2) plus where development is happening.
5. **Recommended stack (rank 1):** GameNative v1.4.1, with Proton 11.0-3 ARM64EC (GameNative proton-wine), FEX 2611.1-gn-9, vkd3d-proton 3.1-gn1 (or a master build), a Turnip A8xx build that includes WinNative mesh-shader emulation (Banners-Turnip `v27.0.0-20261127-r3-A8xx` or StevenMXZ `v40`), and `VKD3D_FEATURE_LEVEL=12_2`. GameNative is GPL-3.0, Gradle-buildable, and has a documented intent API (`app.gamenative.LAUNCH_GAME`) that takes a `container_config` JSON with env vars, so it can be driven from adb.
6. **No public report** of a mesh-shader D3D12 game (Alan Wake 2 etc.) running *playably* on Adreno 8xx was found. The only public statements are the patch authors' claims that the patches target "DirectX 12 Ultimate games such as FINAL FANTASY VII REBIRTH and Alan Wake 2" and that they fixed FF7 Rebirth GPU hangs on A8xx [C].

---

## 1. Apps / front-ends

| App | Latest (date) | Open source / license | Build system | adb-drivable | Swap Wine / emu / vkd3d / DXVK / driver |
|---|---|---|---|---|---|
| **GameNative** (utkarshdalal) | **v1.4.1**, 2026-11-25 (stable). v1.4.1-prerelease 2026-11-19 [V] | Yes, GPL-3.0, Kotlin [V] | Android Studio / Gradle; `git submodule update --init --recursive` first [V README] | **Yes**: exported `MainActivity` with action `app.gamenative.LAUNCH_GAME` (extras `app_id` int, `game_source`, `exe`, `exec_args`, `container_config` JSON ≤50 KB) and URI `gamenative://run?appid=…&gamesource=…&exe=…&exec_args=…` [V, `IntentLaunchManager.kt`] | Yes. Per-container Proton/Wine (x86_64 or ARM64EC `.wcp`), FEX or Box64, DXVK, vkd3d-proton, Turnip/wrapper drivers through component manifests [V release notes]. Intent `container_config` keys include `envVars`, `graphicsDriver`, `graphicsDriverVersion`, `dxwrapper`, `dxwrapperConfig`, `box64Version`, `box64Preset`, `wow64Mode`, `cpuList`, `videoMemorySize` and more. There is **no** intent key for the Wine/FEX version, so set that in the container beforehand [V] |
| **Winlator** (official, brunodev85) | **v11.2.0**, 2026-08-19 [V] | Yes. The `brunodev85/winlator` repo holds the app as a public **submodule** `brunodev85/winlator-app` (last push 2026-11-20), plus `vortek` and `gladio` submodules [V] | Gradle (app) plus native CMake parts | Partly: `XServerDisplayActivity` reads extras `container_id` (int), `shortcut_path`, `exec_path` [V source]. If the activity is not exported, use `su -c am start -n …` (you have root) | Box64 v0.4.4 ships in 11.2, with Turnip v26.2.0 from whitebelyash [V]. Classic glibc x86_64 Wine + Box64 design. The official build does not focus on ARM64EC/FEX |
| **Winlator Cmod** (coffincolors) | cmod_v13.1 (`Winlator-Cmod-v13.1.1.apk`), 2025-08-07. Status post 2025-12-09 says v13.2 is planned [V] | Yes | Gradle | Inherits Winlator shortcuts / extras | Yes (FEX/Box64, drivers). **Stale in 2026** |
| **Winlator Ludashi** (StevenMXZ; Bionic lineage) | **v5-0-h**, 2026-11-14 (`bionic-ludashi.apk`, `bionic-vanilla.apk`, `redmagic-build.apk`) [V] | Yes | Gradle | Shortcut extras (Winlator-derived); direct offline launch added in v5-0-h [V notes] | ARM64EC containers with FEXCore, optional WowBox64 for 32-bit [C]. Swappable Wine/FEX/Box64/DXVK/vkd3d/Turnip |
| **Winlator Bionic** (Pipetto-crypto / Succubussix) | Original `Succubussix/winlator-bionic-glibc` archived 2025-06-30 [C, search]; `Pipetto-crypto/winlator` has no GitHub releases [V API] | Yes | Gradle | — | Superseded by Ludashi / Bannerlator |
| **Winlator glibc / "Amod"** (afeimod) | `10.1hotfix-Amod3fix2`, 2025-12-02 [V] | Yes | Gradle | Winlator extras | Box64-centric, older base |
| **Winlator Frost** | No official GitHub repo found (`MrPurple666/winlator` returns 404) [V] | — | — | — | Not evaluated |
| **WinNative** (WinNative-Emu, Max/MaxsTechReview) | **v0.8.0-beta**, 2026-10-12 (Standard/Ludashi/Antutu/PUBG APKs) [V] | Yes, GPL-3.0 [V] | Gradle (CI repo) | Winlator-style shortcuts (not verified) | Own Turnip (`WinNative-Emu/Drivers` v1.19, 2026-09-30), own `proton-wine`. Origin of the mesh-shader and wave32 Turnip patches [V] |
| **Bannerlator** (The412Banner; continuation of "Winlator Star Bionic") | **3.2.2**, 2026-11-25 [V] | Yes | GitHub Actions / Gradle | Winlator-style (not verified) | Wine/Proton list by family, Box64/FEX, Turnip (Banners-Turnip), Wayland containers, Linux runtime [V] |
| **WinHub** (winhub-emu) | **2.0**, 2026-11-21 [V] | Yes (GitHub) | Gradle | not verified | GE-Proton defaults, Wayland path [V notes] |
| **DroidDeck** (Droid-Deck) | **0.7.11**, 2026-11-25 [V] | Yes, GPL-3.0, "100% open source" [V] | Gradle + Docker, NDK, Rust, Go, MinGW [C README] | Terminal inside the app. No documented launch intents [C] | Valve's **native ARM64 Linux Steam client** plus ARM64 Proton (DroidDeck-Proton, GE-based) plus FEX, gamescope, and DD-Turnip (Linux glibc ICD with mesh-shader emulation). No proot by default since 0.7.11. Zero-copy present with DD-Turnip ≥0.9.0 [V notes] |
| **GameHub** (XiaoJi / GameSir) | 6.x line (6.0.6/6.0.7 mid-2026; 6.2.0 reported) [R/press] | **No**, closed source. Community mods (BannerHub) patch it with apktool/smali [C] | n/a | No documented API. Launch intent carries no gameId [C BannerHub] | Component manager in BannerHub (DXVK, VKD3D, Box64, FEXCore, drivers) [C]. **Not recommended** for an adb-driven, reproducible setup |
| **Termux + termux-x11 + Wine** | termux-x11 `nightly` (2026-11-15) [V]. Termux packages: `wine-stable` 11.0, `hangover-wine` 11.16 (Wine ARM64EC/WoW64 + FEX DLLs from AndreRH/hangover) [V build.sh]. Box64 is **not** packaged in termux-packages (404) [V] | Yes | Termux build scripts | **Fully scriptable** from adb (`run-as`/`su`, `am start` for termux-x11, env vars directly) | Everything is manual: DXVK/vkd3d-proton DLL install, Turnip via a bionic ICD (`VK_ICD_FILENAMES`, e.g. `android/` from DD-Turnip or the A8xx adrenotools zip). Most work, most control |
| **Hangover** (AndreRH) – Wine ARM64EC + FEX | **hangover-11.16**, 2026-08-30 (Debian/Ubuntu arm64 tars + `hangover_11.16_dlls.tar`) [V] | Yes | Wine autotools + llvm-mingw | via Termux/chroot | Upstream-style Wine + FEX ARM64EC |
| **Mobox** (olegos2) | Archived (last push 2024-11-23) [V] | — | — | — | Dead |
| **Box64Droid** (Ilya114) | Last push 2026-05-15 [V] | Yes | Termux scripts | yes | Low activity |

**Memory overhead notes (12 GB device).**
- GameNative 1.4.x: gamescope "use less memory and CPU"; shared shader and FEX caches [V notes].
- Winlator 11.2 adds "an option to save memory on run games from Steam" [V].
- DroidDeck 0.7.11 drops proot, cutting CPU overhead. Its DroidDeck-Bionic test build claims lower memory use [C].
- GameNative proton-wine exposes `WINEVMEMMAXSIZE` to cap the virtual address space for FEX environments [V].
- Practical tip (well known, not specific to these apps): disable Android's phantom-process killer, e.g. `adb shell settings put global settings_enable_monitor_phantom_procs false`. Expect a heavy D3D12 title to be RAM-bound, because 12 GB is shared between CPU, GPU and Android.
- ntsync: GameNative Proton 11.0-3 falls back to a userspace ntsync when `/dev/ntsync` is absent [V]. The S25U stock kernel is very unlikely to ship ntsync (unverified). KernelSU could load a module, but that is untested.

---

## 2. x86-64 emulators: Box64 vs FEX

### Box64 [V]
- Latest **v0.4.4**, 2026-08-02. Previous: v0.4.2 (2026-04-20), v0.4.0 (2026-01-03). <https://github.com/ptitSeb/box64/releases/tag/v0.4.4>
- v0.4.4 brings DynaCache on by default (compressed, up to 2 GB), a `box64-configurator`, and DRM-accuracy improvements. v0.4.2 brought Vulkan overlay support, SteamRT3 and Proton 11 support, and ARM64 dynarec speed-regression fixes.
- **AVX/AVX2:** `BOX64_AVX` defaults to **2 on ARM64** ("fully implemented in DynaRec"). Level 2 exposes AVX, AVX2, BMI1/2, FMA, F16C, VAES, ADX, VPCLMULQDQ and RDRAND [V docs/USAGE.md].
- Tuning relevant to large multithreaded games [V USAGE.md]:
  - `BOX64_DYNAREC_STRONGMEM` 0..4 (default 0; 4 = QEMU-like TSO).
  - `BOX64_DYNAREC_WEAKBARRIER` (default 1; 2 = drop last write barriers).
  - `BOX64_DYNAREC_VOLATILE_METADATA` (default 1: uses PE volatile metadata to target barriers in 64-bit Windows games).
  - `BOX64_DYNAREC_BIGBLOCK` (default 2; 3 for Wine programs; 0 for heavy JIT / many threads like Unity).
  - `BOX64_DYNAREC_CALLRET` (default 2).
  - `BOX64_DYNAREC_SAFEFLAGS` (default 1).
  - `BOX64_DYNAREC_FASTNAN` / `FASTROUND` (default 1 = fast).
  - `BOX64_DYNAREC_X87DOUBLE`.
  - `BOX64_DYNAREC_DIRTY` (0/1/2).
  - `BOX64_DYNAREC_ALIGNED_ATOMICS` (faster, but SIGBUS on unaligned LOCK ops).
  - `BOX64_DYNAREC_PAUSE` (spinlock help).
  - `BOX64_DYNAREC_WAIT=0` (interpreter while compiling, for massively multithreaded/JIT programs).
  - `BOX64_DYNAREC_NATIVEFLAGS`, `BOX64_DYNAREC_DF`, `BOX64_DYNAREC_FORWARD`, `BOX64_MAXCPU`, and `BOX64_DYNACACHE*`.
  - Most are "Available in WowBox64" (the 32-bit WoW64 module used in ARM64EC containers).
  - A reasonable starting point for a big DX12 title: `BOX64_DYNAREC_BIGBLOCK=3 BOX64_DYNAREC_STRONGMEM=1 BOX64_DYNAREC_CALLRET=1 BOX64_DYNAREC_SAFEFLAGS=1 BOX64_DYNAREC_WEAKBARRIER=1`, then step STRONGMEM up only if you see crashes or races. This is my suggestion, not a measured preset.

### FEX [V]
- Latest **FEX-2611.1**, 2026-11-11 (minor bump of FEX-2611, 2026-11-05). Monthly cadence: 2610 (10-07), 2609 (09-08). <https://github.com/FEX-Emu/FEX/releases/tag/FEX-2611.1>. Source-only release (no assets).
- 2611 highlights: CPU index through TPIDRRO_EL0 (needs a kernel patch; makes RDPID/RDTSCP correct under Wine), `preserve_all` on mingw (x87 speed-up), SHA256 peephole (about 1.9x), inline 128-bit division (about 5x), SERIALIZE and AVX-NE-Convert. 2611.1 moves SVE/AVX out of the host-feature hash into the process hash for the disk cache.
- **AVX/AVX2 without SVE256:** supported since FEX-2407 via the AVX128 path ("should work on all arm64 devices"; covers AVX2, FMA3, F16C, BMI1/2, VAES, VPCLMULQDQ) [V fex-emu.com/FEX-2407]. It is enabled unless `HostFeatures=disableavx` [V Config.json.in]. Oryon has no SVE, so this is the path the 8 Elite uses.
- **TSO options** [V Config.json.in]:
  - `TSOEnabled` (default true).
  - `VectorTSOEnabled` (default false).
  - `MemcpySetTSOEnabled` (default false).
  - `HalfBarrierTSOEnabled` (default true).
  - `StrictInProcessSplitLocks` (default false).
  - `VolatileMetadata` (default true: uses PE volatile metadata, with the config wiring fixed in 2611.1).
  - Also: `Multiblock` (default true), `SMCChecks` (default mtrack), `X87ReducedPrecision`, `MonoHacks`, and `HostFeatures` toggles for LRCPC/LRCPC2/atomics/AFP.
- **Wine integration:** ARM64EC (`libarm64ecfex.dll`, set at `HKLM\Software\Microsoft\Wow64\amd64`) and a WoW64 x86 module. Upstream Wine "has various things missing for full FEX/ARM64EC support" according to the FEX wiki, which points to a fork [V wiki]. The FEX maintainer says integration must be wired for ARM64EC or WoW64, and a pure-arm64 FEX build adds nothing (issue #5222, closed 2026-07-01) [V]. Wine 11.22 (dev, 2026-11-13) adds AVX support in the x86-on-ARM64 emulation path [C press: linuxiac/ubuntuhandbook/gamingonlinux]. Android apps use Valve/Proton-based ARM64EC builds (GameNative proton-wine carries "bylaws' arm64ec patches" for FEX) [V].
- GameNative ships its own FEX fork: **gn-9 = FEX-2611.1 + GameNative patches** (`FEXCore-2611.1-gn-9.wcp`, 2026-11-26) [V].

### Which is faster for heavy games on the 8 Elite (2026)?
- **No rigorous public head-to-head on the 8 Elite was found.** One YouTube GTA V comparison exists, but it is on the 8 Gen 3 with FEX 2510 vs Box64 0.3.8 [R, numbers not extracted].
- Architectural argument (my analysis): in an **ARM64EC** prefix, Wine itself, and any ARM64EC-built DXVK/vkd3d-proton (including dxil-spirv shader translation), run as **native arm64 code**. Only the game's x64 code is JIT-translated by FEX. In a classic Winlator x86_64-Wine + Box64 container, the Wine PE side and the x64 vkd3d-proton DLLs run through the dynarec. For a CPU- and shader-compile-heavy D3D12 title, that favours FEX/ARM64EC. Box64's per-game tunables are more mature for edge cases. Box64 also works as WowBox64 for 32-bit inside ARM64EC containers.
- Ecosystem signal [V]: GameNative, Ludashi, WinNative, Bannerlator/WinHub and DroidDeck all default to FEX/ARM64EC. Valve funds FEX, and vkd3d-proton 3.1 lists "Steam Frame" (Qualcomm, aarch64) as a supported platform.
- **Verdict:** FEX 2611.x ARM64EC first, with Box64 0.4.4 (Box64 Wine or WowBox64) as the fallback when FEX misbehaves. Measure both on the actual program; an A/B test in GameNative just switches the container emulator.

---

## 3. vkd3d-proton

### Versions [V]
- **v3.1**, 2026-10-28: `vkd3d-proton-3.1.tar.zst`. Previous: v3.0.1 (2026-05-06), v3.0b (2025-12-10).
- v3.1 notes:
  - Adds `VK_EXT_descriptor_heap` support, opt-in in 3.1. It was to be enabled by default "imminently on master".
  - SM 6.9 and Agility SDK 619 features.
  - View instancing exposed by default.
  - "Steam Frame is now a supported platform, so various fixes catering to QCOM hardware have been added, and aarch64 builds are supported."
  - Workarounds for games that assume Wave32 on AMD GCN and QCOM.
  - UE5 / RE Engine detection to help Mesa drivers.
- v3.0.1: various fixes so Turnip passes the vkd3d-proton test suite; deferred clears and discards plus render-pass suspend/resume for tilers; a Vulkan TRANSFER queue for COPY queues.
- **Master (late Nov 2026)** [V commits]:
  - Legacy structurizer removed (2026-11-25).
  - Static app DB moved to JSON.
  - "Add optimized vtable for descriptor heap copies on Turnip".
  - "Do not engage CPU timeline waits on VkQueue starved platforms … e.g. Turnip. It only exposes one VkQueue".
  - "Add denorm quirks for a7xx + Elden Ring".
  - Wave32 workarounds (ARC Raiders, Half Sword).
  - Descriptor-heap robustness workarounds for DD2 and NBA 2K27 "since the 3.2 update" (master is versioned 3.2-dev).
- GameNative ships **vkd3d-proton 3.1-gn1**: v3.1 plus upstream commit 563eb6ca, which fixes `OpenExistingHeapFromAddress` without `VK_EXT_external_memory_host` (this broke UE5 titles on Turnip) [C, GameNative PR #2343].

### Requirements [V README + `libs/vkd3d/device.c` on master]
- **Hard minimum:** Vulkan 1.3; descriptor indexing with ≥1,000,000 UpdateAfterBind descriptors (all types except UBO); `samplerMirrorClampToEdge`, `shaderDrawParameters`, `VK_EXT_robustness2`, `VK_KHR_push_descriptor`.
- **Should have:** `VK_EXT_image_view_min_lod`.
- **Highly recommended:** `VK_EXT_mutable_descriptor_type` and `VK_EXT_descriptor_buffer`. Newest path: `VK_EXT_descriptor_heap`.
- **ResourceBindingTier:** `options->ResourceBindingTier = D3D12_RESOURCE_BINDING_TIER_3;` is hardcoded.
- **Heap size:** CBV/SRV/UAV heaps above the D3D12 minimum (up to 16 M) are exposed only with `VK_EXT_descriptor_heap` **and** a GPU upload heap (ReBAR-like). Otherwise they are hardcoded "to the minimum numbers required by D3D12" (1 M).
- **Binding path:** with descriptor_buffer + mutable it uses the descriptor-buffer path. A Turnip-specific heap layout (`heap_128_16_planar`) exists for the descriptor_heap path.
- **SM 6.6 requires:** `computeDerivativeGroupLinear`, `shaderBufferInt64Atomics`, `shaderInt8`, and required subgroup size for the compute stage. SM 6.7 adds `shaderMaximalReconvergence` + `shaderQuadControl`. SM 6.8 follows automatically.
- **Mesh shader tier 1:** `VK_EXT_mesh_shader` with `meshShader` **and** `taskShader` features. **This is required.** There is no fallback, and D3D12 MS/AS shaders are translated to Vulkan task/mesh shaders.
- **Sampler feedback 0.9:** `shaderInt64` + `shaderImageInt64Atomics`.
- **Native FL 12_2 additionally needs:**
  - ROVs (`fragmentShaderPixelInterlock`).
  - Conservative raster tier 3.
  - Tiled resources tier 3.
  - DXR 1.1.
  - VRS tier 2.
  - Depth bounds.
  - `Int64ShaderOps`.
  - Copy-queue timestamps.
  - `CastingFullyTypedFormatSupported`.
  - "VP and RT array index from any shader".
- **Overrides:**
  - `VKD3D_FEATURE_LEVEL=12_2` forces FL 12_2. It raises reported RT tier to 1.1, ResourceBindingTier 3, TR tier 3, CR tier 3, SM ≥6.5, MeshShaderTier 1 and SamplerFeedback 1.0 **in the reported caps only**.
  - `VKD3D_SHADER_MODEL=6_6` (or similar) also exists [V source].
  - Other useful `VKD3D_CONFIG` flags: `nodxr`, `single_queue`, `no_upload_hvv`, `force_host_cached`, `breadcrumbs`.
- **Implication for Adreno 830:** use the spoof to get past the game's FL 12_2 check. You still need a driver that really exposes `VK_EXT_mesh_shader` (the patched Turnip), or mesh PSO creation fails. If the program actually issues DXR calls, they will fail, because Turnip has ray *query* but no ray-tracing *pipeline*.

### Known Adreno-specific forks and patches
- GameNative `vkd3d-proton-3.1-gn1` (UE5 heap fix) [C].
- DXVK/VKD3D ARM64EC `.wcp` packages from Arihany/WinlatorWCPHub, used by GameNative for DXVK 3.1.1 ARM64EC [C].
- Upstream itself now carries Turnip/QCOM workarounds: a7xx denorm quirk, wave32 clamps, no CPU timeline waits on single-queue Turnip, the Turnip heap vtable [V].
- Known Adreno issues: no wave32 on A8xx (64-wide waves) without the half-wave patch [C Banners-Turnip]; fp16 denorm problems on a7xx [V vkd3d commit]; a single VkQueue on Turnip [V vkd3d commit]; GMEM corruption on A830, so `TU_DEBUG=sysmem` is recommended [C whitebelyash / Banners].

---

## 4. Adreno 830 Vulkan drivers

### 4.1 Mesa Turnip upstream (verified from `docs/features.txt` on Mesa main, fetched 2026-11-27)
| Feature | Turnip upstream |
|---|---|
| `VK_EXT_mesh_shader` | **Not listed for tu** (DONE only for anv/gfx12.5+, lvp, nvk, radv, vn) |
| `VK_EXT_descriptor_buffer` | DONE (tu) |
| `VK_EXT_descriptor_heap` | **Not listed for tu** (anv, lvp, radv, vn). Note: vkd3d-proton master already has a Turnip descriptor-heap vtable, which suggests work in progress, but no Turnip MR was found |
| `VK_EXT_mutable_descriptor_type` / VALVE | DONE (tu) |
| `VK_KHR_shader_atomic_int64` (buffer 64-bit atomics) | DONE (tu/**a740+**). Coverage of gen8 not explicitly stated |
| `VK_EXT_shader_image_atomic_int64` | DONE (tu/a740+). WinNative's Android driver adds a patch to *advertise* it for typed 64-bit atomics (Hogwarts Legacy, FF7 Rebirth) [C], which suggests it is not exposed on all A8xx builds |
| `VK_EXT_subgroup_size_control` | DONE (tu) |
| `VK_KHR_compute_shader_derivatives` | DONE (tu) |
| `VK_KHR_shader_maximal_reconvergence` / `VK_KHR_shader_quad_control` | DONE (tu) / DONE (tu/a660+) |
| `VK_KHR_fragment_shading_rate` | DONE (tu/a7xx+) |
| `VK_EXT_conservative_rasterization` | DONE (tu/a7xx+) |
| `VK_EXT_fragment_shader_interlock` (ROV) | **Not for tu** |
| `VK_KHR_ray_query` / `VK_KHR_ray_tracing_pipeline` | DONE (tu/a740+) / **not for tu** |
| BC textures (`textureCompressionBC`) | Exposed by Turnip on Adreno 6xx+ (the main reason Windows-on-Android apps use Turnip). Not re-verified for gen8 in this survey |

- **Gen8 / A830 support status:** Mesa 26.0 merged Adreno Gen 8 support, aimed at Snapdragon X2 [C Phoronix]. By mid/late 2026, A830/A829/A810 base entries, UBWC 5/6 KGSL support and VPC cache groups are upstream; A825 is MR 46716; VPC typo fix MR 46551 (in Mesa since 2026-11-20). A Turnip KGSL zero-timeout poll fix (MR 44838) gave big D3D12 gains on A750 [C Banners-Turnip release notes with MR links].
- Remaining Android/A8xx pieces are still carried downstream in whitebelyash's `mesa-unified` `turnip/gen8` branch: UBWC gralloc detection, `disable_gmem`, `TU_DEBUG=deck_emu` Steam Deck spoof, A810/A812 fixes [C].
- Known: "GMEM rendering produces glitchy picture on A830 (write page faults), disable it with `TU_DEBUG=sysmem`" [C whitebelyash tu_v32].

### 4.2 Community Turnip builds for A8xx (adrenotools zips)
| Build | Latest | Mesh shader emulation | Notes |
|---|---|---|---|
| **Banners-Turnip `A8xx`** (The412Banner) | `v27.0.0-20261127-r3`, 2026-11-27, Mesa main `8972cf7`, Vulkan 1.4.368. Hourly CI, "not tested on a device" [V] | **Yes** (A8xx build only): WinNative patches 0001 mesh (compute), 0002 half-wave subgroup (wave32), 0003–0005 A8xx hang fixes; DroidDeck shuffle-broadcast patch; 64 KiB shared memory [V notes] | Tips: `TU_DEBUG=sysmem` on A830 if glitchy, `TU_DEBUG=deck_emu` if a game refuses Qualcomm. Also `-Linux` (glibc) and `-Wayland` variants, and Banners-AIO |
| **StevenMXZ Turnip v40** (`Turnip_v27.0.0-R3`) | 2026-11-23, single driver for a6xx/a7xx/a8xx [V] | **Yes, per repo**: `patches/a8xx/mesh-and-compute`, `0002-scope-pipeline-and-mesh-to-a8xx.patch` [V repo listing]. Issue #8 says "v39 / Mesa 27" builds expose mesh via compute emulation [C] | GameNative's manifest "Turnip Gen8 V38" comes from StevenMXZ [C PR #2343]. Whether V38 already had mesh emulation is unclear |
| **WinNative-Emu/Drivers** | Android `v1.19` (2026-09-30, Mesa 26.3-devel); Linux `linux-v0.1.2` (2026-09-29) [V] | The **Linux** Turnip has "mesh shaders and wave32 subgroups for DX12 Ultimate" and "fix A8XX GPU hangs in FINAL FANTASY VII REBIRTH" (v1.18 notes) [V]. Whether the Android zips include mesh emulation is unclear (README lists image-int64-atomics advertisement, RedMagic fix, disable_gmem) [C] | Balanced (`-b`) and Performance (`-p`, forces `PWR_MAX`) variants |
| **DroidDeck DD-Turnip** | `DD-Turnip-v1.0.0`, 2026-11-26, Mesa 27.0.0-devel `edce88a3` [V] | **Linux driver only**: mesh emulation, half-wave subgroups, A8xx cube/bindless/IB fixes [V patch table]. Android driver (`DD-Turnip-Emu`) does not list mesh | Used by DroidDeck's Linux runtime |
| **whitebelyash Mainline Turnip** | `tu_v32`, 2026-09-19 (turnip/gen8 branch) [V] | No | Base gen8 stack |
| **faux123 Turnip** | README: tested on A830 (AYN Odin 3); lists `VK_EXT_mesh_shader`, RT pipelines, `VK_EXT_descriptor_heap`, shader_object, barycentrics and quad control as **not exposed**; ray query works [C] | No | No releases published on GitHub at time of check |
| **K11MCH1** | `v26.0.0-rc08` (2026-01-08) with a "very beta" a8xx Turnip [V] | No | Stale for A8xx |

How the emulation works [V patch header, MaxsTechReview, 2026-09-27]: "Task and mesh shaders are compiled as compute shaders that write their outputs into a device-wide ring. A generated vertex shader then pulls one vertex per primitive corner out of the ring in a non-indexed draw, so render passes containing mesh draws run in sysmem mode." Indirect draws build tables on the GPU. The patch advertises `taskShader` and `meshShader`, with no multiview, FSR or queries in mesh. Limits: 128 invocations, 256 output vertices/primitives, 28 KiB mesh shared memory, 32 KiB output memory. These match the D3D12 MS/AS limits.

### 4.3 Qualcomm proprietary drivers for A8xx (adrenotools)
- **StevenMXZ/Adreno-Tools-Drivers** [V]:
  - `v891.17` "Qualcomm Driver v891.17 for Adreno A8xx" (2026-11-24, credits OnickerMeow).
  - `v891.14` (2026-11-06).
  - `v891.11` (2026-10-23, "extracted from Xiaomi sources").
  - `v886.6` is for A7xx.
- **K11MCH1/AdrenoToolsDrivers** [V]: `v840` (2026-01-14, from Meta Ray-Ban glasses) and `v837` (Quest 3). Both are labelled "For a7xx. Maybe a6xx", so they are not A8xx drivers.
- **Mesh shader on A830 with Qualcomm drivers:** **not confirmed**. A user's analysis of v891.14 binaries, assisted by Google Gemini, claims Qualcomm exposes `VK_EXT_mesh_shader` only on Adreno 840 (8 Elite Gen 5) and gates A830 by chip ID [R, StevenMXZ issue #8, closed "Not planned" 2026-11-26]. A GalaxyS25-Edge bug report (BananaNative issue #34) notes mesh draws being skipped because the extension was unavailable [C]. No vulkan.gpuinfo.org A830 report could be retrieved (dynamic page).
- Qualcomm drivers on Android do not expose BC texture compression. That is why Winlator-family apps use Turnip or a "wrapper" driver for D3D games. I did not re-verify this for v891.x, so treat it as an assumption. Qualcomm's driver also lacks vkd3d-proton's preferred extensions on many versions.
- **"Wrapper" drivers:** GameNative's `wrapper-gamenative` ("work correctly on almost all Mali, PowerVR and Exynos devices", 1.4.1) [V] and the Winlator-lineage Vulkan wrapper (`WRAPPER_BLIT=1` env referenced by Banners-Turnip) [C]. These target non-Adreno or system-driver use and do not add mesh shaders.
- **Conclusion for driver choice:** for this program, use **Turnip A8xx with WinNative mesh emulation**. A Qualcomm proprietary driver is worth testing only as a curiosity for non-mesh paths.

---

## 5. Public reports: D3D12 mesh-shader games on Adreno 8xx
- **Alan Wake 2:** I found no public report (Reddit, Discord summaries, GitHub, press) of AW2 running on Adreno 8xx under any of these stacks. The only references are patch-author claims. Banners-Turnip says that without the WinNative patches, "DirectX 12 Ultimate games such as FINAL FANTASY VII REBIRTH and Alan Wake 2 … render wrong or not at all"; with them, mesh shaders are emulated [C]. AW2 has had a non-mesh-shader path since patch 1.0.16.1 (March 2024; GTX 1050 can launch it, slowly) [C Notebookcheck]. AW2 specifically may therefore run without `VK_EXT_mesh_shader` if the device reports MeshShaderTier NOT_SUPPORTED, i.e. **without** forcing `VKD3D_FEATURE_LEVEL=12_2`. Worth A/B testing for your program if it has a similar fallback.
- **FINAL FANTASY VII REBIRTH:** WinNative Linux Turnip v1.18 notes "fix A8XX GPU hangs in FINAL FANTASY VII REBIRTH" and "add mesh shaders and wave32 subgroups for DX12 Ultimate" [V]. That implies it was being run on A8xx (most likely in WinNative's Linux/gamescope path), but no FPS or playability numbers were published.
- **How (the route these reports imply):** Proton/Wine ARM64EC + FEX + vkd3d-proton 3.x + Turnip A8xx with WinNative mesh and half-wave patches + `TU_DEBUG=sysmem` (+ optionally `deck_emu`).

---

## 6. Ranked recommendation

### Rank 1: GameNative (best balance of A8xx focus, openness and adb control)
- **App:** GameNative **v1.4.1** (2026-11-25), GPL-3.0, Gradle build.
- **Wine:** GameNative proton-wine **Proton 11.0-3 ARM64EC** (`proton-wine-11.0-3-arm64ec.wcp.xz`, 2026-11-26, marked "testing purposes only"). If 11.0-3 is unstable, use the app's default Proton 11.0-2 build.
- **Emulator:** **FEX 2611.1-gn-9** (ARM64EC for x64; WowBox64 or FEX WoW64 for any 32-bit helpers).
- **vkd3d-proton:** **3.1-gn1** (shipped in-app). Optionally an ARM64EC master build later, for the newest Turnip fixes.
- **DXVK (for dxgi):** 3.1.1 ARM64EC (in-app) or upstream **v3.2** (2026-11-26).
- **Driver:** **Banners-Turnip `v27.0.0-20261127-r3-A8xx.zip`** (mesh and wave32 emulation included). Alternatives: StevenMXZ **v40**, or GameNative's bundled "Turnip Gen8" after confirming it exposes `VK_EXT_mesh_shader` (check `vulkaninfo` or vkd3d-proton logs for "Enabling support for SM 6.6" / MeshShaderTier).
- **Env vars:** `VKD3D_FEATURE_LEVEL=12_2`; `TU_DEBUG=sysmem` (mesh passes are sysmem anyway; GMEM glitches on A830); `TU_DEBUG=deck_emu` only if the program refuses Qualcomm; `VKD3D_CONFIG=nodxr` only if no DXR is needed (note the FL override still *reports* DXR 1.1); `VKD3D_DEBUG=info` while bringing up.
- **adb example:**
  ```
  adb shell am start -a app.gamenative.LAUNCH_GAME -n app.gamenative/.MainActivity \
    --ei app_id <id> --es game_source CUSTOM_GAME \
    --es container_config '{"envVars":"VKD3D_FEATURE_LEVEL=12_2 TU_DEBUG=sysmem","graphicsDriverVersion":"<imported driver>"}'
  ```
  Check the exact component and `GameSource` names on-device (`adb shell dumpsys package app.gamenative`). The package id and `CUSTOM_GAME` source name are assumptions to confirm.

### Rank 2: DroidDeck (best if the program is a Steam title and you want Valve's ARM64 Linux stack)
- DroidDeck **0.7.11** + DroidDeck-Proton (ARM64) + FEX + **DD-Turnip v1.0.0** (Linux ICD with mesh emulation) + gamescope.
- No proot; zero-copy present.
- Less adb-friendly (no documented intents; in-app terminal), and less control over individual components.

### Rank 3: Winlator Ludashi v5-0-h / WinNative 0.8.0-beta / Bannerlator 3.2.2
- ARM64EC FEXCore containers with fully swappable Wine, FEX/Box64, DXVK, vkd3d and Turnip.
- Pair with the same Banners-Turnip A8xx or WN-Turnip driver.
- Driving them from adb goes through Winlator-style shortcut extras (`container_id`, `shortcut_path`) with `su -c am start`.
- Choose WinNative if you want the patch author's own builds, and Bannerlator if you want hourly Turnip integration.

### Rank 4: Termux + termux-x11 (nightly) + hangover-wine 11.16 (Wine ARM64EC + FEX)
- Maximum scriptability and reproducibility.
- You must hand-install vkd3d-proton/DXVK and a bionic Turnip ICD (e.g. the `android/` driver from DD-Turnip or the Banners A8xx zip, via `VK_ICD_FILENAMES`).
- Upstream-ish Wine lacks some of the Proton/FEX integration patches.

### Not recommended for this goal
- **GameHub:** closed source, not drivable.
- **Official Winlator 11.2:** Box64 x86_64-Wine design, older Turnip; fine as a Box64 A/B reference.
- **Cmod / Amod:** stale.
- **Mobox:** archived.
- **Qualcomm proprietary v891.x:** no confirmed mesh shader on A830.

---

## 7. Key uncertainties / things to verify on-device
1. Whether the chosen A8xx Turnip really exposes `VK_EXT_mesh_shader` + `taskShader` on **your** A830 under One UI 9 / Android 17 (KGSL/gralloc changes can break Turnip). Check with `vulkaninfo` or the vkd3d-proton log ("DX Ultimate supported!" will **not** appear natively; look at MeshShaderTier).
2. Whether `shaderBufferInt64Atomics` / `shaderImageInt64Atomics` are exposed on gen8 (features.txt says "a740+"). Without them there is no SM 6.6.
3. Performance of compute-emulated mesh shading (sysmem-only passes, extra ring bandwidth). There are no public FPS numbers for any mesh-shader title on A8xx.
4. Wave32-dependent shaders (`WaveSize(32)`) on 64-wide A8xx: the half-wave patch is new; the Banners notes say double-threadsize had to be disabled for correct subgroup math on A830.
5. Whether your program actually uses DXR, sampler feedback, ROVs or tiled-resources tier 3. The FL 12_2 spoof reports them, but Turnip cannot back DXR pipelines or ROVs.
6. FEX vs Box64 speed for your binary: unmeasured; A/B test it.
7. The 12 GB RAM ceiling and Android LMK behaviour with a heavy game plus FEX caches.
8. Proton 11.0-3 ARM64EC is labelled "testing purposes only".
9. Several A8xx drivers are hourly CI builds "not tested on a device".

---

## 8. Download URLs (official repos / releases only; HEAD-checked 2026-11-27, all HTTP 200)

**Apps**
- GameNative v1.4.1: <https://github.com/utkarshdalal/GameNative/releases/download/v1.4.1/gamenative-v1.4.1.apk> (release page <https://github.com/utkarshdalal/GameNative/releases/tag/v1.4.1>)
- DroidDeck 0.7.11: <https://github.com/Droid-Deck/DroidDeck/releases/download/0.7.11/DroidDeck-0.7.11.apk>
- Winlator Ludashi v5-0-h: <https://github.com/StevenMXZ/Winlator-Ludashi/releases/download/v5-0-h/bionic-ludashi.apk>
- WinNative v0.8.0-beta: <https://github.com/WinNative-Emu/WinNative/releases/download/v0.8.0-beta/WinNative-v0.8.0-beta-Standard-signed.apk>
- Bannerlator 3.2.2: <https://github.com/The412Banner/Bannerlator/releases/download/3.2.2/Bannerlator-3.2.2-standard.apk>
- WinHub 2.0: <https://github.com/winhub-emu/winhub/releases/download/2.0/WinHub-2.0-standard.apk>
- Winlator (official) 11.2: <https://github.com/brunodev85/winlator/releases/download/v11.2.0/Winlator_11.2.apk>
- Winlator Cmod 13.1.1: <https://github.com/coffincolors/winlator/releases/download/cmod_v13.1/Winlator-Cmod-v13.1.1.apk>
- termux-x11 nightly: <https://github.com/termux/termux-x11/releases/tag/nightly>
- Termux app: <https://github.com/termux/termux-app/releases> (version not checked in this survey)
- Hangover 11.16 (Wine ARM64EC + FEX): <https://github.com/AndreRH/hangover/releases/tag/hangover-11.16>
- GameHub (closed source, for reference only): <https://gamesir.com/support/downloads>

**Wine / emulators**
- GameNative proton-wine 11.0-3 ARM64EC: <https://github.com/GameNative/proton-wine/releases/download/proton-11.0-3-20261126/proton-wine-11.0-3-arm64ec.wcp.xz>
- GameNative FEX gn-9 (FEX-2611.1 based): <https://github.com/GameNative/FEX/releases/download/gn-9/FEXCore-2611.1-gn-9.wcp>
- FEX upstream FEX-2611.1 (source): <https://github.com/FEX-Emu/FEX/releases/tag/FEX-2611.1>
- Box64 v0.4.4 (source; assets are x86 lib bundles): <https://github.com/ptitSeb/box64/releases/tag/v0.4.4>

**Translation layers**
- vkd3d-proton v3.1: <https://github.com/HansKristian-Work/vkd3d-proton/releases/download/v3.1/vkd3d-proton-3.1.tar.zst>
- DXVK v3.2: <https://github.com/doitsujin/dxvk/releases/download/v3.2/dxvk-3.2.tar.gz>
- DXVK 3.1.1 ARM64EC (WinlatorWCPHub, used by GameNative): <https://github.com/Arihany/WinlatorWCPHub/releases/download/DXVK-ARM64EC/dxvk-arm64ec-3.1.1.wcp>

**GPU drivers (adrenotools zips)**
- Banners-Turnip A8xx (mesh + wave32 emulation): <https://github.com/The412Banner/Banners-Turnip/releases/download/v27.0.0-20261127-r3/Turnip-v27.0.0-20261127-r3-A8xx.zip>
- StevenMXZ Turnip v40 (v27.0.0-R3): <https://github.com/StevenMXZ/Adreno-Tools-Drivers/releases/download/v40/Turnip_v27.0.0-R3.zip>
- DroidDeck DD-Turnip v1.0.0 (Android emu package): <https://github.com/Droid-Deck/Drivers/releases/download/DD-Turnip-v1.0.0/DD-Turnip-Emu-v1.0.0.zip>
- WinNative WN-Turnip 1.19 (balanced): <https://github.com/WinNative-Emu/Drivers/releases/download/v1.19/WN-Turnip-1.19-b_Axxx.zip>
- whitebelyash Mainline Turnip V32: <https://github.com/whitebelyash/AdrenoToolsDrivers/releases/download/tu_v32/mainline-turnip-V32.zip>
- Qualcomm v891.17 for A8xx (repack, for comparison only): <https://github.com/StevenMXZ/Adreno-Tools-Drivers/releases/download/v891.17/v891.17.zip>

---

## 9. Sources consulted (primary)
- GitHub releases API for: ptitSeb/box64, FEX-Emu/FEX, HansKristian-Work/vkd3d-proton, doitsujin/dxvk, utkarshdalal/GameNative, brunodev85/winlator, termux/termux-x11, K11MCH1/AdrenoToolsDrivers, The412Banner/Banners-Turnip, The412Banner/Bannerlator, WinNative-Emu/WinNative, WinNative-Emu/Drivers, Droid-Deck/Drivers, Droid-Deck/DroidDeck, GameNative/proton-wine, GameNative/FEX, StevenMXZ/Adreno-Tools-Drivers, StevenMXZ/Winlator-Ludashi, whitebelyash/AdrenoToolsDrivers, coffincolors/winlator, afeimod/winlator-mod, winhub-emu/winhub, AndreRH/hangover.
- vkd3d-proton master `libs/vkd3d/device.c` (FL / SM / mesh / heap logic) and README: <https://github.com/HansKristian-Work/vkd3d-proton>
- Mesa `docs/features.txt` (main): <https://gitlab.freedesktop.org/mesa/mesa/-/blob/main/docs/features.txt>
- WinNative mesh-shader patch (via Banners-Turnip): <https://github.com/The412Banner/Banners-Turnip/blob/A8xx/patches/a8xx-winnative/0001-tu-Emulate-VK_EXT_mesh_shader-with-compute.patch>
- GameNative `IntentLaunchManager.kt` and `AndroidManifest.xml`: <https://github.com/utkarshdalal/GameNative/tree/master/app/src/main>
- Winlator app `XServerDisplayActivity.java`: <https://github.com/brunodev85/winlator-app>
- Box64 `docs/USAGE.md`: <https://github.com/ptitSeb/box64/blob/main/docs/USAGE.md>
- FEX `Config.json.in`, FEX-2407 and FEX-2611 posts, ARM64EC wiki: <https://github.com/FEX-Emu/FEX>, <https://fex-emu.com/FEX-2407/>, <https://wiki.fex-emu.com/index.php/Development:ARM64EC>
- StevenMXZ issue #8 (mesh gating rumour): <https://github.com/StevenMXZ/Adreno-Tools-Drivers/issues/8>
- faux123 Turnip README: <https://github.com/faux123/turnip-faux123-driver>
- GameNative PR #2343 (driver/vkd3d manifest): <https://github.com/utkarshdalal/GameNative/pull/2343>
- Press (secondary): Phoronix (Mesa 26.0 Gen 8), Notebookcheck (AW2 1.0.16.1), Linuxiac/UbuntuHandbook/GamingOnLinux (Wine 11.22), Android Authority (GameNative/GameHub).
