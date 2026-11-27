# STATUS — VIctory-Belobug-AMD on Galaxy S25 Ultra

## Now
- **Milestone:** M5 ✅ 16:12. M6 (prologue loads) blocked by invalid SPIR-V from dxil-spirv (root cause found 17:20) + phone reboot 17:19.
- **Verified 17:20** (`spirv-val` on dumps `logs/run_20261127_171034_S1_death/spv/`): the 3 FS that Turnip refuses (572aa24f…, 378d9b8d…, 1702c955…) are invalid SPIR-V ("block exits the loop … not via a structured exit") → Turnip `tu_spirv_to_nir` returns NULL → VK_ERROR_OUT_OF_HOST_MEMORY (tu_shader.cc:3949). Compute 835ffa8c… (bound just before exit 3) has a loop merge block with **no terminator** + a bad selection branch → crash in spirv_to_nir (hypothesis for the exit). 4 of 33 dumped shaders invalid. Upstream dxil-spirv has no newer fix (1 commit ahead, unrelated).
- **Fixes built (not yet tested on phone):** (a) vkd3d-proton patch: terminate open SPIR-V blocks with OpUnreachable (verified offline: 835ffa8c gets past that error). (b) Turnip own build `vs25-p1` (Banners A8xx recipe + patch `patches/turnip/0001`): on spirv_to_nir failure retry with unstructured CFG (`nir_lower_goto_ifs`). Driver copied to `work/turnip-vs25-p1/` (sha256 6978519d…).
- **Phone reboot 17:17 — cause verified** (`logs/reboot_20261127_173632/wd_full.txt`): system_server watchdog; binder thread in `am kill-all` (killAllBackgroundProcesses) held the AMS lock while waiting in `ProcessList.writeLmkd` for lmkd, which was stopped → deadlock → reboot. Stopping lmkd is unsafe in itself. Reconnected 17:36 (USB, root OK), `persist.adb.tcp.port=5555` set, lmkd started, SSD back 17:38.
- **17:38** 8 GB swap file `/data/swap/swapfile` prio 5 (before zram prio -2), user suggestion. Deployed vkd3d 0002 (arm64ec) + driver TurnipVS25p1 (gfx.version). Run with both fixes started 17:39.
- **17:47 verified:** offline spirv2nir (host Mesa debug build) — Mesa's structured-CFG prepass (`vtn_build_structured_cfg`) rejects the 4 invalid shaders even with MESA_SPIRV_FORCE_UNSTRUCTURED; patch 0001 v2 skips that prepass on the unstructured path → all 33 dumped shaders parse (structured: 4 fail). On phone (17:56): "unstructured retry OK" for the FS.
- **18:04 verified:** next crash = `err:vulkan:vkCreateGraphicsPipelines Exception 0xc0000005 in Unix call` (WINEDEBUG=+seh) creating mesh 236b78b2… + FS 572aa24f…; title then exits 3. Cause: my Turnip builds (p1/p2) used the old A8xx workflow recipe (tu8_kgsl_26) which lacks Max's WinNative series (mesh shaders via compute) → Turnip has no mesh support. Release r3 = combined workflow A8xx leg (`a8xx_gen8.patch` + `patches/common/apply_common.sh`). Rebuilding p3 with that recipe + 0001.
- **18:11 M6 verified** (`evidence/20261127_181113_M6_prologue_title.png`): driver p3 = r3 combined A8xx recipe (WinNative mesh) + 0001 v2; 52 unstructured retries OK; prologue title card shown. Then 3D at 0.03-0.1 fps (17-31 s/frame: first-use pipelines, 1.6 GB first-frame copies), 89 pipelines refused (most: barycentrics = SV_Barycentrics/GetAttributeAtVertex, unsupported by Turnip).
- **Kills 18:12:59 / 18:19:58 verified** (killinfo): lmkd killed app.gamenative main process, adj 0, reasons 3/2 (swap/thrashing) while ~11-16 GB swap free. lmkd refuses LMK_PROCPRIO from non-owner clients (tried `scripts/lmkprot`, verified "attempts to modify a process registered by another client"). Now lmkd thresholds tuned (see phone changes 18:21).
- **18:26 verified** kill reason text: "device is low on swap (11027316kB < 209712kB) and thrashing (319%)" — Samsung lmkd judges swap low by another measure; limit likely decayed after kills of other apps. Next test: decay 0 + 720p output.
- **18:33 verified:** Samsung lmkd ignores thrashing_limit/decay for its "low swap + thrashing" kill (killed again at 301% with limit 2000, decay 0); it kills app.gamenative only after "No processes to kill with adj score >= 850" → the real fix is less memory. dmesg: KgslShmemUsage peaked at **7.7 GB** (GPU memory; vkd3d sees 5.3 GB "card" use).
- **18:36 verified leak:** a victory.exe from the 18:06 run (main thread exited, 12 threads alive, reparented to init) kept 1.8 GB GPU + RAM for 30 min (so runs 18:14-18:33 had ~1.9 GB less). `kill -9` freed it (KgslShmemUsage 1.94 GB → 93 MB, MemAvailable 7.85 GB). launch/stop now kill every uid-10412 process (`scripts/phone_kill_uid.sh`).
- **18:37:** VIctory patch 0004 (VICTORY_IDLE_LISTS=64, VICTORY_IDLE_LISTS_MB=64; default 512/256 MB idle host lists, each keeping Turnip command memory). Subagents: (1) offline A830 shader check harness; (2) Turnip VK_EXT_external_memory_host on KGSL (for VICTORY_INPLACE zero-copy, audit lever #11, 2-5 GB).
- **18:50-19:00 in-place (verified):** Turnip 0002 v2 (cached non-coherent types accepted; EFAULT → GPU-read-only retry; logs) + VIctory 0005 (pre-touch) + VICTORY_INPLACE=1: 214 windows (113 MB) in place. View memory (the title's 6.1 GiB page pool) cannot go in place: Wine maps sections as shared file mappings and KGSL ADDR import refuses file-backed VMAs (EINVAL); VIctory 0006 (VICTORY_INPLACE_VIEWS) kept but off.
- **19:03 verified (KGSL debugfs):** victory GPU memory 6.0 GB in ~220 blocks of 16+ MB (vkd3d chunks), 4 GB CPU-mapped; = VIctory's windows 2.5 GB + RTs 0.74 + textures 0.54 + rest. Not a leak.
- **19:04 ROOT CAUSE of thrashing (verified, maps):** the title's page pool section is a Wine temp file `.wine/.wineserver/server-*/tmpmap-* (deleted)` on **/data (f2fs flash)**, mapped shared → title memory is file-backed: writeback to flash + file refaults (= lmkd "thrashing 300%"). Fix: tmpfs mounted over that `.wineserver` dir (init mount ns, uid 10412, app_data_file label; `scripts/phone_wineserver_tmpfs.sh`, called by launch.sh). Verified wineserver sees it (1.0 GB on tmpfs at 19:05).
- **19:12 verified:** with Wine sections on tmpfs the run survives 7+ min in 3D with no lmkd kill (PSI full ~7-10% vs 18%). Screen still black: per frame ~250 draws done, ~1,500 dropped waiting for pipelines (1,300 queued, not shrinking) + ~3,000 indirect dropped. Only 1 of 5 VIctory pipeline workers runs (D state, swap-in); others idle on futex. VIctory's D3D12 pipeline library failed to create ("no host pipeline library: pipelines are not kept") while VKD3D_SHADER_DUMP_PATH was set (forces pipeline_library_ignore_spirv) — dump path removed for the next run. Per-frame CPU: protections 2.1 s, guards 1.7 s, snapshot compares 1.2 s (2.3 GB compared, from CARD_BUFFERS=0), heaps' records wait 1.2 s.
- **Next:** long warm-up run (Mesa disk cache), then re-run; memory: page pool → memfd + udmabuf so KGSL can import it (zero-copy windows, -2.5 GB GPU); barycentrics (62 pipelines refused).
- **19:20 offline harness (subagent, `scripts/offline_check.sh`, full store 25,790):** ok 17,960; unstructured-only ok 2,141; **barycentric PS fail 4,648** (SPV_AMD/KHR barycentrics unsupported by Turnip); **dxil-spirv SIGSEGV 965** (CFG structurizer, mostly CS) + 74 timeouts. Summary `logs/offline_check_20261127_190333_phone_store_summary.txt`. Subagent now implementing VK_KHR_fragment_shader_barycentric in Turnip (patch 0003).
- **19:24 verified:** VIctory pipeline library was refused by vkd3d (E_INVALIDARG for non-null zero-length blob) → vkd3d patch 0003; library now created (`cache/pipelines`). View memory: page pool maps each 64 KiB page as its own view → VIctory 0007 accepts runs of consecutive committed RW regions; with tmpfs sections KGSL imports them (memfd/shmem ADDR import verified with `scripts/udmabuf_test`).
- **19:29 verified:** in place 3,054 windows / 1.15 GB (was 214 / 113 MB); copies of title memory 3.06 → 1.75 GB at the same point; later 2.3 GB as new windows arrive (734 let go on remaps). KGSL ~5.3 GB at 19:32 (was ~6.2).
- **Rule change:** do NOT stop lmkd any more (D12 revised). Next: deploy fixes, run prologue with lmkd ON, cut memory (KGSL 4.7 GB is the big item).
- **Last Telegram report:** 19:32. Procedure: zoom on chat header = "i 4 crisiatrici" BEFORE paste and BEFORE Enter. NEVER press Escape inside Telegram.

## Decisions (why)
- D1 Work dir for code: `C:\Users\Pluto\Documents\work\` (keeps the dump dir clean). VIctory cloned at `work\victory`, base commit `4eb6cfdf9e61cb112f1f811344ec0dd309eddd6c` (2026-11-26).
- D2 SSD layout: dump copied to `D:\victory\game` (exFAT, Samsung T7 931 GB). Existing user folders on D: untouched. **Verified 14:50**: robocopy 208.6 GB OK; SHA-256 of all 109 files identical (`logs/sha_src.txt` vs `logs/sha_ssd.txt`).
- D3 Shader store translated on the PC (offline): 25,790 shaders, 199 untranslatable (unused GS, as README says), 183 s, 979 MB in `work\vcache\shaders` (verified: `logs/shaders.log`). **Caveat (audit):** store keys include host wave width / heap limit / AMD flags → must re-translate with phone parameters (`VICTORY_HOST_WAVE`, `translate --warm all`). VIctory diag build OK in 1m39s.
- D4 App = **GameNative v1.4.1** (open source, adb intent `app.gamenative.LAUNCH_GAME` with `app_id`/`game_source=CUSTOM_GAME`, container JSON editable as root). Survey: `work/research/stack_survey.md`. Root makes a debuggable rebuild unnecessary for data access.
- D5 Wine = GameNative Proton 11.0-2 ARM64EC (bundled), emulator = FEX 2611-gn-7 (bundled, ARM64EC). Upgrade to Proton 11.0-3 / FEX gn-9 later only if needed.
- D6 Driver = **Banners-Turnip v27.0.0-20261127-r3-A8xx** loaded through **our own ICD json** (`VK_ICD_FILENAMES=.../BannersA8xx-r3/icd.json`), NOT GameNative's wrapper ICD. Why: verified the A8xx build exposes VK_EXT_mesh_shader (task+mesh) and `vkCmdDrawMeshTasksEXT` resolves (`logs/vkprobe_banners.txt`).
- D7 vkd3d-proton: upstream 3.1 + patch (mesh shaders without barycentrics). Why: vkd3d-proton 3.1 disables EXT_mesh_shader globally when `VK_KHR_fragment_shader_barycentric` is missing (UE5 workaround, `device_workarounds.c:1090`); Turnip A8xx lacks barycentrics → MeshShaderTier 0 natively (verified 15:20). Forcing `VKD3D_FEATURE_LEVEL=12_2` only fakes the cap → DispatchMesh calls a NULL pointer (verified 15:16).
- D8 GameNative CustomGames root is `/sdcard/Android/data/app.gamenative/CustomGames/<game>/` (+ `.gamenative` {"appId":N}); the app migrates it to `/data/data/app.gamenative/CustomGames/<game>/` on first launch. Files written as root need owner 10412 and SELinux `u:object_r:app_data_file:s0:c156,c257,c512,c768`.
- D9 Audio: container `audioDriver=alsa` (PulseAudio path never consumed Wine's WASAPI stream → title audio mixer stalled → 27 s assert).
- D10 `VICTORY_BORDERLESS=1` (patch 0004): title window = borderless popup over the 1280x720 screen; fixes white flicker every ~0.5 s under GameNative's gamescope (user observed; 12 rapid screenshots identical after).
- D11 Shader store key: `VICTORY_HOST_RDNA` env must win over the AMD device probe (patch 0003); phone store re-translated 16:28 with key 2c96d2af3d9f7f47 = phone key (verified both logs). Cache hits 7/0 misses on phone.
- D12 (REVISED 17:30: stopping lmkd most likely caused the 17:19 phone reboot → never stop lmkd again) Memory killers: lmkd keeps its own adj table (fed by ActivityManager) → writing /proc oom_score_adj does NOT protect from lmkd. All deaths 16:37/16:43/16:49 = lmkd killing app.gamenative (adj 0, reason 3). For test runs: `NO_LMKD=1 scripts/launch.sh` stops lmkd (`setprop ctl.stop lmkd`), `scripts/stop.sh` restarts it; kernel OOM killer still works and honours -900 on our processes (oomguard).
- D13 GPU memory on Turnip/KGSL is pinned (unevictable): 4.7 GB at the 16:37 kill (sysrq Mem-Info GpuTotal). Memory profile v2 (`configs/mem_profile_v2.txt`): TEXTURE_MAX=256, TEXTURE_BUDGET_MB=512, CARD_BUFFERS=0, MEMORY_CARD_MB=128 + audit set.

## Inventory (verified)
### Phone (verified: `logs/phone_inventory.txt`, adb 14:25)
- SM-S938B, build S938BXXUCDZIF, Android 17 (SDK 37), One UI 9.0, SoC SM8750 (8 Elite: 6×3.53 GHz + 2×4.47 GHz Oryon), Adreno830v2 max 1.2 GHz.
- Kernel 6.6.127-android15-8 (GKI, 4K pages), PAGE_SIZE 4096.
- MemTotal 11,379,708 kB; MemAvailable ~6.1 GB at idle; zram0 12 GB swap (`ram_expand_size=8192`), swappiness 100.
- /data 218 GB, 123 GB free. Battery 100 %, 22.5 °C, USB powered.
- Root: KernelSU **Jailbreak mode (LKM)** v32687-5 → root is lost on reboot: NEVER reboot. `su -c id` → uid 0 (verified 14:30). SELinux enforcing.
- Wi-Fi IP 192.168.178.132. GOS/Game Booster installed.
- Vulkan (Banners Turnip A8xx in container, `logs/vkprobe_banners.txt`): Mesa 27.0.0-devel 8972cf7, Vulkan 1.4.368, 177 ext, one 8334 MB heap (UMA). Has mesh_shader, descriptor_buffer, mutable_descriptor, atomic_int64, image_atomic_int64, subgroup_size_control, robustness2, memory_budget, BC textures. **Missing:** shaderFloat64, fragment_shader_barycentric, **external_memory_host** (matters for VICTORY_INPLACE / OpenExistingHeapFromAddress).
### PC (verified)
- Ryzen AI 9 HX 470, Radeon 890M, 27.6 GB RAM, Windows 11. MSVC 14.44 + SDK 26100, Rust 1.98.1, gh, Python 3.12, WSL Ubuntu 24.04 (mingw-w64 13, meson 1.3.2, glslang 15.1).
### Dump (verified: `scripts/check_dump.sh .` → 104/104 layout entries present, non-empty)
- ~209 GB. `game_scarlett_master.exe` 120,181,760 B.

## Versions / URLs (sha256 in `work/downloads/sha256.txt`)
- VIctory-Belobug-AMD `4eb6cfd` — https://github.com/Belobug/VIctory-Belobug-AMD, Rust 1.98.1 x86_64-pc-windows-msvc.
- GameNative v1.4.1 apk sha256 4bd5ea97… https://github.com/utkarshdalal/GameNative/releases/tag/v1.4.1 (source tag commit 14c59053).
- Banners-Turnip A8xx r3 sha256 36576a87… https://github.com/The412Banner/Banners-Turnip/releases/tag/v27.0.0-20261127-r3
- vkd3d-proton v3.1 (4522cc1a) + patch `victory-s25` branch in WSL `~/vkd3d-proton`.
- Also downloaded (unused yet): Proton 11.0-3 arm64ec wcp, FEX gn-9 wcp, StevenMXZ Turnip v40.

## Measurements
(none yet)

## Phone changes (and how to revert)
| When | Change | Revert |
|---|---|---|
| 14:33 | `device_config set_sync_disabled_for_tests persistent` (was `none`) | `device_config set_sync_disabled_for_tests none` |
| 14:33 | `device_config put activity_manager max_phantom_processes 2147483647` (was unset) | `device_config delete activity_manager max_phantom_processes` |
| 14:33 | `settings put global settings_enable_monitor_phantom_procs false` (was unset) | `settings delete global settings_enable_monitor_phantom_procs` |
| 14:33 | `svc power stayon true` → `stay_on_while_plugged_in`=15 (was 0) | `settings put global stay_on_while_plugged_in 0` |
| 14:37 | `adb tcpip 5555` (adbd also on TCP until reboot) | `adb usb` |
| 14:55 | Installed app.gamenative 1.4.1 | `adb uninstall app.gamenative` |
| 14:58 | `appops set app.gamenative MANAGE_EXTERNAL_STORAGE allow`; `dumpsys deviceidle whitelist +app.gamenative` | `appops set ... default`; `dumpsys deviceidle whitelist -app.gamenative` |
| 15:07 | Added `contents/VKD3D/3.1-1`, `contents/adrenotools/BannersA8xx-r3` (+icd.json) in app data; container CUSTOM_GAME_1001 edited via `scripts/gn_container.py` | delete those dirs / reset container in app |
| 15:27 | /sdcard/victory/{game(minimal 134 MB),cache(shader store 968 MB),data,logs}; custom game CustomGames/victory (container CUSTOM_GAME_1002) | delete /sdcard/victory, remove game in app |
| 15:31 | SSD ejected from PC (CM_Request_Device_Eject on its USB parent); Telegram request to move it at 15:34 | — |
| 16:52+ | lmkd stopped during test runs (`setprop ctl.stop lmkd`); oom_score_adj -900 on uid 10412 processes (process-local) | `setprop ctl.start lmkd` (in scripts/stop.sh) |
| 17:36 | `setprop persist.adb.tcp.port 5555` (TCP adb survives reboots) | `setprop persist.adb.tcp.port ""` |
| 17:38 | swap file 8 GB `/data/swap/swapfile`, `swapon -p 5` (not persistent across reboot) | `swapoff /data/swap/swapfile; rm -r /data/swap` |
| 17:38 | contents/adrenotools/TurnipVS25p1 (own Turnip build), container 1002 gfx.version=TurnipVS25p1 | gfx.version=BannersA8xx-r3; rm the dir |
| 19:04 | tmpfs (size 14g, uid 10412, label app_data_file:s0:c156,c257,c512,c768) mounted over `/data/user/0/app.gamenative/files/imagefs_shared/home/xuser-CUSTOM_GAME_1002/.wine/.wineserver` in init mount ns (not persistent) | stop app; `nsenter -t 1 -m -- umount <dir>` |
| 19:00 | debugfs mounted at /sys/kernel/debug (read KGSL per-process allocations) | `umount /sys/kernel/debug` |
| 18:26 | lmkd: `device_config put lmkd_native thrashing_limit_decay 0`; `resetprop ro.lmk.thrashing_limit 2000`, `ro.lmk.thrashing_limit_decay 0`, `ro.lmk.swap_free_low_percentage 1`, `ro.lmk.swap_util_max 100` (were unset); `ctl.restart lmkd`. Container env VICTORY_OUTPUT=1280x720 | `device_config delete lmkd_native thrashing_limit_decay`; ro.lmk.* vanish on reboot (or resetprop --delete); env-=VICTORY_OUTPUT |
| 18:21 | lmkd tuning: `device_config put lmkd_native thrashing_limit 2000`, `thrashing_limit_critical 3000` (was 300), `swap_free_low_percentage 1`; `resetprop ro.slmk.swap_free_low_percentage 1` and `ro.slmk.2nd.swap_free_low_percentage 1` (were 10); `setprop sys.lmk.slmk_16up_swap_free_low_percentage 1` (was 40); `setprop ctl.restart lmkd` | `device_config delete lmkd_native thrashing_limit; device_config put lmkd_native thrashing_limit_critical 300; device_config delete lmkd_native swap_free_low_percentage; resetprop ro.slmk.swap_free_low_percentage 10; resetprop ro.slmk.2nd.swap_free_low_percentage 10; setprop sys.lmk.slmk_16up_swap_free_low_percentage 40; setprop ctl.restart lmkd` (ro/sys props also reset on reboot) |
| 18:15 | Mesa shader cache cap: container env MESA_SHADER_CACHE_MAX_SIZE=4G | env back to 512MB |
| 15:40 | `echo 1048576 > /proc/sys/vm/max_map_count` (was 65530; not persistent) | `echo 65530 > /proc/sys/vm/max_map_count` (or reboot) |

## Verified milestones / tests
- 16:12 **M5** account-picker screen visible on phone (`evidence/20261127_161231_M5_account_picker.png`), 30 fps, frame 1024 at 60 s, no assert. **Root cause of the 27 s assert (`+0x4dcbc9d`)**: title's audio command buffer (98,304 B) full because the audio mixer never advanced: GameNative PulseAudio path did not consume Wine's WASAPI stream. Found by dumping the buffer at the breakpoint (`VICTORY_BREAK_DUMP=1`, patch 0002). Fix: container `audioDriver=alsa`.
- 15:44 **M2** host D3D12 device ready on Adreno 830 (vkd3d 3.1 patched, FL 12_2 forced, SM 6.8); **M4** frames presented (swapchain 1920x1080, 4 images); SSD read OK via `G:` = `/mnt/media_rw/6AEB-3E13/victory/game` (app has gid external_storage from MANAGE_EXTERNAL_STORAGE).
- Ruled out for the assert (one variable each, 15:51-16:08): VIctory play.ps1 switches (E1), virtual pad (E2), FEX COMPATIBILITY preset (E3), MAILBOX present (E6), view-heap cap 1M (PC run with phone settings OK), X11 display server (dxgi crash, E10).
- 15:22 **M1** probe on phone with patched vkd3d-proton (e63b9ef) + Banners A8xx direct ICD: FL 12_1 native (12_2 when forced), SM 6.8, MeshShaderTier 1 (real), mesh triangle PASS (centre 0xff00ff00, corner 0xff000000), no device removal.
- 15:27 Shader store re-translated on PC for phone key (VICTORY_HOST_VIEWS=1000000 VICTORY_RAW_VIEWS=0 VICTORY_HOST_WAVE=64 VICTORY_HOST_RDNA=0, `translate --warm all`): 25,790 translated, 178 s; deployed to /sdcard/victory/cache/shaders (968 MB) 15:32.
- 15:29 **M3** VIctory diag (victory-s25 2c…) launched via `scripts/launch.sh` (container 1002, vlaunch.exe → H:\logs): image mapped, 0 missing imports, Series S console, GameInput, DStorage opened appdata0.rpf/common.rpf, then title breakpoint 0x80000003 (missing archives in minimal game dir). Log `logs/run_*_first3/victory.log`.
- 14:36 D3D12 probe on PC 890M (reference): FL 12_2, SM 6.8, MeshShaderTier 1, RBT 3, 1M-descriptor heap OK, mesh triangle PASS.
- 14:37 Wireless ADB verified (`adb connect 192.168.178.132:5555`).
- 15:04 Probe on phone, stock GameNative (vkd3d 2.14.1 + wrapper Turnip Gen8 V30): `FAIL no D3D12 device`.
- 15:08 Probe on phone, vkd3d 3.1 + Banners A8xx + forced FL12_2: FL 12_2, SM 6.8, RBT 3, 1M heap OK, but mesh tier faked → DispatchMesh NULL call (`logs/probe_*`).
- 15:20 Without forcing: FL 12_1, SM 6.8, MeshShaderTier 0 (vkd3d barycentrics workaround).

## Open problems
- P1 Memory: PC fork ~30 GB private + 10.5 GB VRAM; audit (`work/research/victory_audit.md`) estimates 11-15 GB floor with all switches; needs in-place title memory, which needs external_memory_host (missing on Turnip A8xx) or another way. Phone has ~6-7 GB usable.
- P2 Fault-driven write tracking (~7k write-watch faults + ~500 guard faults per frame, ~100k mprotect/s) is very expensive under Wine+FEX; Android `vm.max_map_count` 65530 likely exceeded (root can raise it).
- P3 Title shaders may need wave32 (Adreno wave64/128), fp64 (missing), barycentrics (missing).
