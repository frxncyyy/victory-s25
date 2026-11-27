# Mandate: VIctory-Belobug-AMD on a Galaxy S25 Ultra

This file is the full brief behind the `/goal`. Read all of it before acting. Re-read it,
together with `STATUS.md`, after every context compaction. Where the two seem to disagree,
the `/goal` text wins.

## 1. The job

- **What you are porting.** https://github.com/Belobug/VIctory-Belobug-AMD is a fork of
  VIctory, a compatibility layer that runs an Xbox Series title on Windows x64 PCs, using the
  user's own dump of the game. It is a PC project.
- **Your target.** Make it run on a Samsung Galaxy S25 Ultra through an Android Windows
  stack: Winlator, GameNative, or anything better you find. That stack is Wine, an x86-64
  emulator, vkd3d-proton for D3D12 on Vulkan, and an Adreno driver.
- **What you choose.** You pick every component.
- **What you patch.** You patch VIctory, vkd3d-proton, the driver or the app wherever needed.
- **Every change to VIctory must assume:**
  - Wine instead of Windows;
  - x86-64 code emulated on ARM64;
  - vkd3d-proton instead of a native D3D12 driver;
  - an Adreno GPU with unified memory.
- **Phase A.** The game reaches player-controlled gameplay in the prologue with correct
  rendering. Frame rate does not matter yet.
- **Phase B.** Only after Phase A: make it run as fast as the phone allows.
- **What is already settled.** This is achievable. The game itself fits in under 10 GB of
  RAM and VRAM combined. VIctory's current memory use is unoptimised and can be cut
  massively. The work is to find the best combination of experimental stack, drivers and
  patches, and to make it lean. Do not spend time debating whether it is possible.

## 2. Fixed constraints

- **The phone.**
  - Galaxy S25 Ultra: Snapdragon 8 Elite, Adreno 830, 12 GB of RAM shared by CPU and GPU,
    256 GB of storage.
  - It stays connected to this PC by USB. The user has turned automatic screen lock off.
- **The game files.**
  - Use only the user's own dump, which is on an external SSD (or on this PC).
  - Never download game files, dumps or keys from anywhere.
  - Never upload any game content anywhere.
- **The SSD.** It is attached to this PC for now. It moves to the phone exactly once, when
  you ask for it (§8).
- **Autonomy.** The user will not intervene. Ask for human action only for the cases in §12.
- **Graphics.**
  - Ray tracing off.
  - The lowest graphics settings the game allows, and lower than the Series S profile
    where the game still renders correctly.
- **Reports.** Telegram reports through Computer Use (§11).
- **Sub-agents.** At most 2 running at once (§14).

## 3. How to work

- **`STATUS.md` is your memory.** Keep it in the working directory and keep it short. Put
  a "Now" block at the top: milestone, current hypothesis, next step, time of the last
  Telegram report. Below it, keep these sections:
  - decisions and why they were taken;
  - exact versions and URLs of every component;
  - measurements;
  - every system change made on the phone, with how to revert it;
  - open problems.
- **Facts versus guesses.** In `STATUS.md`, mark every claim as **verified** (with the
  command or log that proves it) or **hypothesis**. Never build on an unverified
  hypothesis without testing it first.
- **Build a fast loop before you debug.** Write scripts early, in `scripts/`:
  - `deploy` (push builds and configs);
  - `launch` (start the game through the app, from adb, with no taps);
  - `stop`;
  - `logs` (pull the VIctory, Wine and vkd3d logs and a filtered logcat into a
    timestamped folder);
  - `shot` (`adb exec-out screencap -p` into `evidence/`);
  - `experiment` (one run, which appends a CSV row: time, build, settings, mean and p95
    frame time, peak memory, battery temperature).
- **Keep your context clean.** Send long outputs to files and read only the relevant
  lines. Never paste multi-megabyte logs into the conversation.
- **One variable at a time.** Change one thing, measure it, and record the result.
- **Time-box every approach.** If an approach shows no measurable progress for about 2
  hours, stop. Write a five-line post-mortem in `STATUS.md`, re-rank the options and switch.
- **Run long tasks in the background.** Builds, shader translation, pipeline warming and
  copies run in the background while you work on something else or watch the clock for
  reports.
- **Keep patches clean.** Make commits in your own branch of each repository you change,
  and export them to `patches/` with one line each explaining why.

## 4. Phase 0: the first 15 minutes

Do these first. The user may still be near the PC, so anything that needs them is caught
now.

1. **Telegram works through Computer Use.**
   - Load the computer-use skill if the session has one.
   - Open Telegram (the desktop app, or web.telegram.org) and open the group
     **"i 4 crisiatrici"**.
   - Post a start message: the goal, a three-line plan, and the rough time you expect to
     ask for the SSD.
   - If Computer Use is unavailable or Telegram is logged out, stop right away with
     `pause_goal` and say exactly what you need.
2. **Phone inventory over adb.** Collect and record in `STATUS.md`:
   - model and build, Android and One UI version;
   - page size and kernel virtual-address size;
   - free RAM with nothing running, and `MemAvailable`;
   - free storage;
   - battery level and temperature;
   - whether Samsung Auto Blocker is on (it blocks USB commands and sideloading);
   - the RAM Plus setting.
3. **SSD inventory on this PC.**
   - Find the device, its filesystem, its free space and the dump.
   - Check that the dump is complete.
   - Check which filesystems the phone can mount read/write from a USB drive. Prefer one
     that is case-insensitive and supports large files (exFAT is the likely candidate).
   - Never format or delete anything that is not also safely stored elsewhere. If the SSD
     would need reformatting and holds unique data, raise it now (§12).
4. **Phone preparation over adb, with no taps.** Record each change in `STATUS.md`.
   - Disable the phantom process killer:
     - `device_config set_sync_disabled_for_tests persistent`;
     - `device_config put activity_manager max_phantom_processes 2147483647`;
     - `settings put global settings_enable_monitor_phantom_procs false`.
   - Exempt the app from battery optimisation.
   - Keep the screen on.
   - Check Game Optimizing Service (GOS) and Game Booster limits, and the device
     performance profile.
5. **Reboots.** Do anything that needs a reboot now, while the USB link is still there.

## 5. Choosing the Android stack

- **Candidates.**
  - GameNative.
  - Winlator and its active forks (official, cmod, Bionic or glibc variants, Ludashi,
    Frost and others).
  - GameHub.
  - Termux-based setups.
  - Wine ARM64EC with FEX.
  - Wine x64 with Box64.
  - Anything newer and better.

  Survey what is current, including nightly and experimental builds.
- **Selection criteria, roughly in order.**
  1. D3D12 Feature Level 12_2 features available in practice, including mesh shaders.
  2. Freedom to swap Wine, the x86-64 emulator, vkd3d-proton and the Vulkan driver.
  3. Full control of environment variables and arguments.
  4. Can be driven from adb with no UI.
  5. Memory overhead of the stack itself.
  6. x86-64 emulation speed, including AVX/AVX2.
- **Prefer open-source apps you can rebuild.** A build of your own, marked debuggable and
  under its own package name, gives you `adb shell run-as` access to the app's private
  data: containers, configs, logs. It also lets you add launch intents or hooks. Without
  that, the app's data is unreachable without root.
- **Storage access.** Grant the app access to the USB volume through adb, for example the
  `MANAGE_EXTERNAL_STORAGE` appop, rather than through the UI. Map the SSD to a Wine drive.
  Measure read throughput from inside the container.
- **Drivers.** Evaluate:
  - Turnip (Mesa) builds and branches for Adreno 8xx, including experimental merge
    requests;
  - the Qualcomm proprietary driver, both the system one and newer ones loaded through
    adrenotools;
  - wrapper drivers.

  Check each candidate from inside the container with an x64 `vulkaninfo.exe`. Look for:
  - `VK_EXT_mesh_shader` (task and mesh shaders);
  - mutable descriptors or descriptor buffers, and their limits (SM 6.6 needs very large
    heaps);
  - `shaderInt64` and 64-bit atomics;
  - subgroup operations and `subgroup_size_control`;
  - robustness2;
  - dynamic rendering;
  - BC texture support;
  - `VK_EXT_memory_budget`.
- **Prove the chain before VIctory.** Build a tiny x64 D3D12 probe. It should:
  - create a device at the highest feature level available;
  - dump `CheckFeatureSupport` (Shader Model, MeshShaderTier, ResourceBindingTier, wave
    ops, Int64 atomics);
  - render a mesh-shader triangle and read it back.

  Run it on the phone under each serious candidate. The probe passing is milestone M1.
- **If no driver exposes working mesh shaders, escalate in this order:**
  1. another driver build or branch;
  2. mesh-shader emulation in vkd3d-proton or a Vulkan layer (compute pre-pass plus
     indirect draw);
  3. a VIctory patch that lowers the title's mesh shaders to compute plus vertex.

## 6. Making VIctory run on that stack

- **Read the fork first:** README, `docs/findings.md`, `docs/architecture.md`,
  `docs/README-fxceless.md`, `docs/replay.md`, `victory.example.toml`, `scripts/play.ps1`.
  Every `VICTORY_*` switch is documented where the code reads it.
- **Build.** Build for x86_64 Windows with what the host offers (native MSVC on Windows,
  cargo-xwin or similar elsewhere), with the pinned toolchain. Use the `diag` profile while
  debugging.
- **Launch.** Port what `play.ps1` does into your `launch` script: settings, arguments,
  paths. Use `--console series-s` and never pass `-RayTracing`.
- **Shaders.**
  - Translate the shader store wherever it is fastest (natively on this PC if the
    translator needs no target GPU) and deploy it to the phone.
  - Run `warm --used` for pipelines on the phone, in the background, before taking any
    measurement.
- **Things to check early, because they behave differently under emulation:**
  - AVX2 paths: the fork uses AVX2 compares. Measure the cost under the emulator; an
    SSE or scalar path may be cheaper once emulated.
  - Write guards based on page faults: signal and exception round-trips are far more
    expensive under Wine plus the emulator. Prefer explicit tracking where the fork
    offers it.
  - Thread counts tuned for a desktop CPU, such as the eight list-translation threads:
    retune them for the phone's cores.
  - Wave64 assumptions from RDNA: request subgroup size 64 explicitly where the driver
    allows it.
  - Windows APIs or behaviours that Wine implements partially or differently.
  - The title's own watchdog: it ends the game when frames take too long, which is likely
    at first.
  - Vendor checks: places where the fork branches on an AMD vendor ID.
- **Milestones** (use them in reports):
  - M0: prerequisites done.
  - M1: D3D12 probe passes on the phone.
  - M2: VIctory starts and creates its device.
  - M3: title code runs.
  - M4: first frame presented.
  - M5: menus and videos render.
  - M6: prologue loads.
  - M7: Phase A done.
  - M8: Phase B baseline.
  - M9: Phase B done.

## 7. Memory

- **Target.**
  - The whole process tree plus GPU allocations fits in what Android leaves available
    with the app in the foreground, minus at least 1 GB of headroom.
  - Zero low-memory kills during the 10-minute Phase A check.
  - Keep pushing lower in Phase B whenever it helps frame time.
- **Measurement.** Use whatever is reachable:
  - `dumpsys meminfo`;
  - `/proc/meminfo`;
  - `/proc/<pid>/smaps_rollup` through `run-as`;
  - `VK_EXT_memory_budget` logged from inside the stack;
  - lowmemorykiller lines in logcat.

  Log peak and steady-state memory for every run.
- **Where to cut.** Measure each candidate before and after:
  - **One copy, not two.** Keep one copy of each title allocation, visible to both CPU
    and GPU (Adreno memory is unified). Drop shadow or mirror copies, CPU snapshots used
    for change detection, and duplicate upload copies.
  - **Reserve, don't commit.** Reserve the title's address ranges and commit them on first
    touch, instead of committing everything upfront.
  - **Bounded buffers.** Put hard caps on staging, upload, journal, record and relay
    buffers.
  - **Shaders and pipelines off the heap.** Keep translated shaders and pipeline data on
    disk (memory-mapped), loaded only when used. Cap the pipeline cache.
  - **Compressed textures.** Keep textures block-compressed wherever the driver supports
    the format. Never expand them to uncompressed formats without a reason.
  - **Smaller budgets.** Use the Series S profile's smaller budgets, a lower output
    resolution, and smaller streaming pools.
  - **The stack itself.** Cap the emulator's code cache. Keep Wine's own footprint small.
  - **Background apps.** Stop them (never uninstall system apps).

## 8. Data layout and the SSD move

- **What goes where.**
  - The SSD holds only the dump, read-only.
  - Builds, the shader store, caches, logs and saves go on the phone's internal storage,
    which stays writable over adb.
- **Before asking for the move, all of these must be true:**
  - the dump is on the SSD and verified;
  - everything else is deployed on the phone;
  - wireless ADB is verified: `adb tcpip 5555`, `adb connect <ip>:5555` and a test
    command, all done with the cable still attached;
  - the battery is above 80%.
- **Why it matters.** The phone has one USB-C port. With the SSD in it, the USB link to
  this PC drops and the phone stops charging from the PC. A USB-C hub with Power Delivery
  pass-through keeps charging; recommend one in the request if the user has it.
- **The request.**
  1. Unmount the SSD cleanly.
  2. Ask on Telegram, in Italian, with exact steps.
  3. Do not pause the goal. Poll over adb every few minutes (`sm list-volumes`,
     `ls /storage`) until the volume appears, and keep working on anything that does not
     need the dump. Repeat the request every 2 hours if the volume has not appeared.
- **Afterwards.** Do not reboot the phone, or you lose wireless ADB.

## 9. Phase A: correct rendering

- **Graphics.**
  - Ray tracing off; confirm it in the log.
  - Series S profile.
  - Output resolution below 1080p: try 1280x720, then lower, as long as the game accepts
    it without artifacts.
  - Every in-game option at its minimum.
  - Beyond Series S: documented patches to the title's settings (shadows, level of detail,
    volumetrics, draw distance, post-processing), kept only if rendering stays correct.
- **Driving the game.** Use the most reliable input method you can build:
  - a scripted-input switch in VIctory, such as a file of timed pad events, which you may
    add yourself;
  - the app's virtual gamepad;
  - key events over adb into the container's X server, with the `VICTORY_KBM_GTA`
    mapping.

  Never tap blindly. Take a screenshot before and after every input and look at it.
  Fixed-coordinate taps have opened the wrong apps before.
- **What "correct" means.** On par with the fork running on PC.
  - **Acceptable:** issues the README lists as known, such as distant flicker, lighting
    that is wrong after walking indoors, and late textures.
  - **Not acceptable:**
    - a black screen;
    - missing or exploded geometry;
    - corrupted textures;
    - broken HUD or text;
    - a crash or device removal within 10 minutes of prologue gameplay.
- **Evidence.**
  - At least 3 phone screenshots of different moments of player-controlled gameplay,
    saved in `evidence/`.
  - Inspect each one and describe in the transcript what it shows.
  - Compare them with reference images. If this PC can run the fork natively, capture your
    own reference images; otherwise use images from the repository's docs and issues.
  - Post them to Telegram.

## 10. Phase B: maximum frame rate

- **Method.**
  - Fix one test scene and one run duration.
  - Measure the mean and p95 frame time from VIctory's logs (or a vkd3d HUD), over at
    least 2 runs per configuration.
  - Record battery temperature and level for each run, and let the phone cool between
    runs so runs are comparable.
  - Keep a change only if it is faster and a screenshot confirms rendering is still
    correct.
- **Levers.**
  - The `VICTORY_PORT_*` switches (`CONSTANTS`, `DESCRIPTORS`, `CBV`, `GUARD`, `JOURNAL`)
    one at a time: results under emulation can differ from PC.
  - `VICTORY_THIN`, `VICTORY_ASYNC_SUBMIT`, `VICTORY_JOIN_PARTS` and thread counts.
  - `VICTORY_FRAME_INTERVAL_MS`.
  - Output resolution.
  - Emulator tuning: dynarec flags, block size, call/return optimisation, memory-ordering
    and TSO options. Be careful: a multithreaded title can break.
  - Wine sync primitives (esync, fsync, ntsync where available).
  - Thread affinity to the prime and performance cores.
  - vkd3d-proton and driver options, and driver versions.
  - Pipeline-cache warmth.
  - Samsung's performance profile and GOS limits.
  - The memory reductions from §7, where they cut traffic.
- **Stop when** the levers are exhausted, or when 3 consecutive experiments each gain
  under 3%.

## 11. Telegram reports

- **Where.** The group "i 4 crisiatrici", through Computer Use. Write in Italian.
- **When.**
  - Every 30 minutes, without fail. Record the time of the last report in `STATUS.md`
    and check the clock between steps. Use a scheduled reminder (CronCreate or similar)
    if the session offers one.
  - Immediately at every breakthrough: each milestone, a first frame, a big FPS jump, or
    a serious blocker.
- **Format.** Short:

  ```
  [HH:MM] Fase A · M4/9 — <cosa è cambiato>
  Blocco: <…> · Prossimo: <…>
  Memoria: <x.x GB> · FPS: <medio / p95, solo in Fase B>
  ```

- **Screenshots.** Attach a phone screenshot for major progress.
- **Before sending,** take a desktop screenshot and confirm the right chat is open.
- **Never send** usernames, paths containing them, email addresses, keys, or game content
  other than screenshots.

## 12. When to involve the user

- **Only these cases:**
  - moving the SSD (§8);
  - the phone unreachable over both USB and Wi-Fi;
  - Telegram needing a fresh login;
  - a system dialog that needs a PIN or biometrics;
  - formatting a disk that holds unique data;
  - anything that needs a purchase or an account.
- **How.**
  - Post a precise request on Telegram: what, why, and exact steps.
  - Keep working on whatever is not blocked.
  - Use `pause_goal` only when nothing useful is left to do.

## 13. Hard rules

- **The phone.** Never unlock the bootloader, flash anything, attempt root or
  factory-reset the phone. On Samsung these are irreversible (Knox).
- **User data.** Never delete or overwrite user data on this PC, the SSD or the phone.
  Every system change must be logged together with how to revert it.
- **Nothing public.** No GitHub issues, pull requests, posts or uploads. The Telegram
  group is the only outward channel.
- **Battery and heat.** If the battery drops below 20%, or battery temperature goes above
  45 °C, pause heavy runs until it recovers.
- **Downloads.** Download tools only from each project's official repository or releases.
  Record versions and hashes.

## 14. Sub-agents

- **Limits.**
  - At most 2 running at the same time; forks count.
  - Always spawn them with `model: "opus"`.
  - Every sub-agent prompt must include: "Do not use the Agent tool and do not spawn
    sub-agents."
- **Good uses.**
  - Surveying current Android stacks, driver builds and mesh-shader support.
  - Auditing VIctory's code for memory waste and for vendor, CPU or Windows assumptions.
  - Analysing a crash dump or log set.
- **Responsibility stays with you.** Verify their conclusions before acting on them.

## 15. Final deliverables

- **`STATUS.md`, final version, with:**
  - the exact versions of the whole stack: app, Wine, emulator, vkd3d-proton, driver,
    VIctory commit plus patches;
  - all settings and configs;
  - the patches in `patches/`, each with a one-line reason;
  - a from-scratch launch script in `scripts/`;
  - a memory and FPS table, from the baseline to the final configuration;
  - open issues;
  - phone changes, and how to revert them.
- **A final Telegram report** with screenshots.
- **A memory entry.** If a persistent Claude memory directory is configured, add an entry
  for this project.
