# RAZDA4A-XEN patches (base `dev` 76b5813, branch `victory-s25` in work/razda-dev)

RAZDA dev is upstream VIctory-Belobug-AMD 4eb6cfd (our old base) plus a squashed import (453597e) and 5 commits. Apply with `git am` onto 76b5813.

- razda/0000 — new, not one of ours: makes the `diagnostics` feature build on RAZDA dev, which failed with E0599 because `slot_story` still called `Vec::get` on the `DynamicBits` bitmask added in 98beb49.
- razda/0001 — `VICTORY_HOST_VIEWS`: same as victory/0001 (applied cleanly). The store key now differs anyway (TRANSLATOR_VERSION 4, new DXIL opts), so the phone's shader store has to be translated again with this build.
- razda/0002 — `VICTORY_KEY_FILE` live keys, scripted sticks/triggers, `VICTORY_BREAK_DUMP`: same as victory/0002, plus a stub for builds without `diagnostics` (our original broke the plain release build).
- razda/0003 — `VICTORY_HOST_RDNA` wins over the AMD probe, logs the store build key, adds `VICTORY_BORDERLESS`: same as victory/0003. RAZDA's `VICTORY_WINDOW_MODE=borderless` only covers its own fallback window, not the title's, so it does not replace this one.
- razda/0004 — idle host-list pool: partly obsolete. RAZDA already has `VICTORY_LIST_IDLE_MOST` (16..4096), an emergency cap of 8 and `VICTORY_LIST_IDLE_TRIM_S`. `VICTORY_IDLE_LISTS` is now an alias for it, and only the 256 MiB bound becomes `VICTORY_IDLE_LISTS_MB`.
- razda/0005 — `VICTORY_INPLACE_TOUCH`: same as victory/0005 (RAZDA does not change inplace.rs).
- razda/0006 — `VICTORY_INPLACE_VIEWS=1`: same as victory/0006. Keep `VICTORY_FILE_PHYSICAL=0` with it, because file-backed sections would be imported in place.
- razda/0007 — in-place views over runs of committed RW regions, plus logs of why memory is refused and why the pipeline library is refused: same as victory/0007.
- razda/0008 — `VICTORY_EARLY=0`: same as victory/0008. RAZDA has no equivalent, and its library still starts every pipeline an earlier run used.
- 0019 028232d VICTORY_LIST_SHED_CALLS=<n> (drop long-recording host lists after their run; IDLE_LISTS min 4) — memory agent, off by default.
- 0020 a6004e0 VICTORY_PRESSURE_AVAIL_MB=<mb> (pressure level from free physical memory: Wine counts swap as commit headroom, so RAZDA's reclaim never fired on the phone) — off by default.
- 0021 ffb8ea6 info log per host shader-visible heap.
- 0022 f870a9a test for 0020.
- 0023 e159985 (render agent d38a51e) VICTORY_TEXTURE_PARTIAL_FRAMES=<n> (frames between reads of a partly mapped texture; 30 default).
- 0024 (render agent a4ac790) VICTORY_INT_VIEWS_FLOAT=1|2: 32-bit-channel UINT/SINT views recreated in the matching FLOAT format (float-typed translated accesses then pass bits unchanged on Turnip).
- 0025 (render agent d84019c) VICTORY_INT_HANDLES=1: typed buffer loads/stores through heap-picked integer-format views use real U32/I32 handles (16/8-bit UINT views on Turnip); changes the shader store key → store `cache-razda-nd-ih`.
- 0026 (render agent 6c47b48, branch victory-s25-mesh) VICTORY_MESH_POISON=1: mesh programs first write NaN positions to every vertex of the declared count, so primitives naming never-written vertices (stale data in Turnip A8xx's shared mesh ring) are dropped instead of drawn as long triangles. Needs store cache-razda-nd-mesh (translated with INT_HANDLES=1 + MESH_POISON=1).
- 0027 (crash agent 4bb6728, branch victory-s25-crash from victory-s25-mesh) VICTORY_BACK_WATCH=1|2 (diagnostics builds): log (1) or also skip (2) copy-back stores into title memory that replace exactly one aligned 32-bit half of a pointer-like 8-byte value (or the last 0x18 bytes of transient-pool pages); grep BACKWATCH.
- 0028 (speed agent 084ddc0, branch victory-s25-speed) VICTORY_THIN_CAP, VICTORY_RECLAIM_KEEP, VICTORY_RECLAIM_IDLE_MS, VICTORY_SNAPSHOT_KEEP_MB (pressure-mode reclaim that does not throw away what each frame rebuilds).
- 0029 (render agent bf47ee0, branch victory-s25-geo from victory-s25-crash) VICTORY_INT_TEXTURES_TYPELESS=1 (with INT_VIEWS_FLOAT=1): host copies of 32-bit-channel UINT/SINT textures made typeless so float-typed accesses pass bits on Turnip (the title's indirect-light buffer is R9G9B9E5 packed in R32_UINT); ambient stand-in gets a float-view variant (LIGHT_FLOAT). VICTORY_ROOT_MISS=1|2: log (and with 2 drop) draws whose root view had no copy of title memory (draw.rs:2090).
- 0030 (render agent 99f973a) lighting diagnostics log lines (stand-in raise via R32_FLOAT view; narrow-channel integer views still converted).
- 0031 (render agent 297a2bc) VICTORY_INT_HANDLES=2: integer-typed handles chosen per slot for typed buffer views in tables and for textureLoad/textureStore of integer-format texture views (all widths); store key; store cache-razda-nd-int2.
- 0032 (= 0028 content, re-exported in range) / 0033 (speed agent 20b8151) VICTORY_OUTPUT_ANY=1: VICTORY_OUTPUT takes any even size 640x360..3840x2160.
- 0034 (render agent 162be9c) INT_HANDLES=2: RAZDA-built table slots marked with their format kind too.
