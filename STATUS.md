# STATUS — VIctory-Belobug-AMD on Galaxy S25 Ultra

## Now
- **Milestone:** M5 ✅ (16:12, menus render on phone, 30 fps, no crash). M1 15:22, M2/M4 15:44, M3 15:29. Next M6 (prologue loads).
- **Hypothesis:** first-boot setup + ToS (user approved "no limits") then story start; memory will be the next wall.
- **Next step:** drive setup with `scripts/key.sh` (VICTORY_KEY_FILE), reach prologue; measure memory; screenshots.
- **Last Telegram report:** 16:13 (M5 + phone screenshot). Cron reminder at :24/:54. Procedure: open Telegram, zoom on chat header = "i 4 crisiatrici" BEFORE paste and BEFORE Enter. NEVER press Escape inside Telegram. Typing via computer-use overwrites the clipboard.

## Decisions (why)
- D1 Work dir for code: `C:\Users\Pluto\Documents\work\` (keeps the dump dir clean). VIctory cloned at `work\victory`, base commit `4eb6cfdf9e61cb112f1f811344ec0dd309eddd6c` (2026-11-26).
- D2 SSD layout: dump copied to `D:\victory\game` (exFAT, Samsung T7 931 GB). Existing user folders on D: untouched. **Verified 14:50**: robocopy 208.6 GB OK; SHA-256 of all 109 files identical (`logs/sha_src.txt` vs `logs/sha_ssd.txt`).
- D3 Shader store translated on the PC (offline): 25,790 shaders, 199 untranslatable (unused GS, as README says), 183 s, 979 MB in `work\vcache\shaders` (verified: `logs/shaders.log`). **Caveat (audit):** store keys include host wave width / heap limit / AMD flags → must re-translate with phone parameters (`VICTORY_HOST_WAVE`, `translate --warm all`). VIctory diag build OK in 1m39s.
- D4 App = **GameNative v1.4.1** (open source, adb intent `app.gamenative.LAUNCH_GAME` with `app_id`/`game_source=CUSTOM_GAME`, container JSON editable as root). Survey: `work/research/stack_survey.md`. Root makes a debuggable rebuild unnecessary for data access.
- D5 Wine = GameNative Proton 11.0-2 ARM64EC (bundled), emulator = FEX 2611-gn-7 (bundled, ARM64EC). Upgrade to Proton 11.0-3 / FEX gn-9 later only if needed.
- D6 Driver = **Banners-Turnip v27.0.0-20261127-r3-A8xx** loaded through **our own ICD json** (`VK_ICD_FILENAMES=.../BannersA8xx-r3/icd.json`), NOT GameNative's wrapper ICD. Why: verified the A8xx build exposes VK_EXT_mesh_shader (task+mesh) and `vkCmdDrawMeshTasksEXT` resolves (`logs/vkprobe_banners.txt`).
- D7 vkd3d-proton: upstream 3.1 + patch (mesh shaders without barycentrics). Why: vkd3d-proton 3.1 disables EXT_mesh_shader globally when `VK_KHR_fragment_shader_barycentric` is missing (UE5 workaround, `device_workarounds.c:1090`); Turnip A8xx lacks barycentrics → MeshShaderTier 0 natively (verified 15:20). Forcing `VKD3D_FEATURE_LEVEL=12_2` only fakes the cap → DispatchMesh calls a NULL pointer (verified 15:16).
- D8 GameNative CustomGames root is `/sdcard/Android/data/app.gamenative/CustomGames/<game>/` (+ `.gamenative` {"appId":N}); the app migrates it to `/data/data/app.gamenative/CustomGames/<game>/` on first launch. Files written as root need owner 10412 and SELinux `u:object_r:app_data_file:s0:c156,c257,c512,c768`.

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
