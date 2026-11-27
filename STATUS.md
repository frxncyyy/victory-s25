# STATUS — VIctory-Belobug-AMD on Galaxy S25 Ultra

## Now
- **Milestone:** M0 (prerequisites) in progress. Started 2026-11-27 14:23.
- **Hypothesis:** stack = GameNative/Winlator-family app rebuilt debuggable + Wine (arm64ec or x64) + FEX/Box64 + vkd3d-proton (patched) + Turnip or Qualcomm driver. Not chosen yet.
- **Next step:** stack/driver survey (subagent A), VIctory audit (subagent B), toolchain install, dump→SSD copy (running), phone prep.
- **Last Telegram report:** 14:39 (M0 status). Cron reminder at :24/:54. Procedure: open Telegram, zoom on chat header = "i 4 crisiatrici" BEFORE paste and BEFORE Enter (14:38 a paste landed in the wrong chat, unsent, deleted). Windows "Click to Do" overlay can steal focus: press Escape.

## Decisions (why)
- D1 Work dir for code: `C:\Users\Pluto\Documents\work\` (keeps the dump dir clean). VIctory cloned at `work\victory`, base commit `4eb6cfdf9e61cb112f1f811344ec0dd309eddd6c` (2026-11-26).
- D2 SSD layout: dump copied to `D:\victory\game` (exFAT, Samsung T7 931 GB). Existing user folders on D: untouched.

## Inventory (verified)
### Phone (verified: `logs/phone_inventory.txt`, adb 14:25)
- SM-S938B, build S938BXXUCDZIF, Android 17 (SDK 37), One UI 9.0, SoC SM8750 (8 Elite, 8 cores, Oryon; atomics, lrcpc, ilrcpc, i8mm, bf16).
- Kernel 6.6.127-android15-8 (GKI, 4K pages), PAGE_SIZE 4096, VmallocTotal 257687552 kB (48-bit VA... to confirm via /proc/self/maps).
- MemTotal 11,379,708 kB; MemAvailable ~6.1 GB at idle; zram0 12 GB swap (`ram_expand_size=8192` RAM Plus setting).
- /data 218 GB, 123 GB free. Battery 100 %, 22.5 °C, USB powered.
- Auto Blocker: `settings get secure auto_blocker_enabled` = null (adb install not yet tested).
- Root: KernelSU (`me.weishu.kernelsu` manager, `ksud samsung-v2.2`), `su -c id` → uid 0 (verified 14:30 after user enabled it). ro.boot.flash.locked=1 / verifiedbootstate green as reported by props.
- Wi-Fi IP 192.168.178.132. GOS/Game Booster installed (`com.samsung.android.game.gos`, `.gametools`, `.gamehome`).
### PC (verified)
- Ryzen AI 9 HX 470, Radeon 890M (RDNA 3.5, SM6.6 + mesh shaders capable), 27.6 GB RAM, Windows 11. No MSVC yet; rustup, gh, Python 3.12 installed via winget 14:30.
### Dump (verified: `scripts/check_dump.sh .` → 104/104 layout entries present, non-empty)
- ~209 GB in working dir. `game_scarlett_master.exe` 120,181,760 B.

## Versions / URLs
- VIctory-Belobug-AMD `4eb6cfd` — https://github.com/Belobug/VIctory-Belobug-AMD, toolchain Rust 1.98.1 x86_64-pc-windows-msvc.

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

## Verified milestones / tests
- 14:36 D3D12 probe on PC 890M (reference): FL 12_2, SM 6.8, MeshShaderTier 1, RBT 3, 1M-descriptor heap OK, mesh triangle PASS (`scripts/probe/d3d12probe.exe`).
- 14:37 Wireless ADB verified: `adb connect 192.168.178.132:5555` + `shell getprop` OK, USB still attached.
- 14:35 GitHub private repo https://github.com/frxncyyy/victory-s25 (whitelist .gitignore: no game content).

## Open problems
- P1 PC fork itself uses ~30 GB private + 10.5 GB VRAM; phone has ~6-7 GB usable. Massive memory cut required (hypothesis: mirrors/shadow copies dominate).
- P2 Mesh shaders + SM6.6 bindless on Adreno 830 under vkd3d-proton: unknown, to survey.
