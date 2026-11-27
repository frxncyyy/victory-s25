# Patches (one line each: why)

## vkd3d-proton (base v3.1 4522cc1a, branch victory-s25)
- `0001-Mesh-shaders-without-barycentrics...patch` — Turnip A8xx has VK_EXT_mesh_shader (compute emulation) but no fragment barycentrics; vkd3d-proton 3.1 disables mesh shaders globally in that case (UE5 workaround). Adds env `VKD3D_MESH_WITHOUT_BARYCENTRICS=1` and profiles for victory.exe / d3d12probe.exe.

## VIctory-Belobug-AMD (base 4eb6cfd, branch victory-s25 in work/victory)
- `0001-VICTORY_HOST_VIEWS...patch` — lets the PC translate the shader store with the phone's key (vkd3d-proton heap 1,000,000 views, no raw twins) instead of probing the PC's AMD GPU; the phone sets the same value at run time.
- `0002-Diagnostics-VICTORY_KEY_FILE...patch` — reliable phone input without a keyboard: keys (and stick/trigger keys) pressed live from a file written over adb; plus `VICTORY_BREAK_DUMP` to see what fills a title buffer at an assert (found the audio stall).
- `0003-...patch` — `VICTORY_HOST_RDNA` must override the AMD device probe so the PC translates the phone's store (key 2c96d2af3d9f7f47); log the store build key; `VICTORY_BORDERLESS=1` borderless fullscreen title window (fixes white flicker under gamescope).
- vkd3d-proton/0002 — dxil-spirv emits loop merge blocks with no terminator (invalid SPIR-V, crashes Mesa spirv_to_nir); add OpUnreachable.
- turnip/0001 — when spirv_to_nir rejects a shader (dxil-spirv's invalid structured CFG), retry through the unstructured path + nir_lower_goto_ifs instead of failing the pipeline.
- victory/0004 — idle host-list pool (512 lists / 256 MB) made configurable: each idle list keeps Turnip command-stream GPU memory on the phone.
- turnip/0002 — VK_EXT_external_memory_host on KGSL (KGSL_USER_MEM_TYPE_ADDR import, probed at load): lets vkd3d-proton OpenExistingHeapFromAddress so VICTORY_INPLACE can use title memory in place on unified memory.
- victory/0005 — before OpenExistingHeapFromAddress, touch every committed RW page (atomic add 0): under Wine write-watched pages are unpopulated/read-only and KGSL pins would get the zero page.
- victory/0006 — VICTORY_INPLACE_VIEWS=1: page-pool view memory also opened in place on Wine/vkd3d (Windows refuses it; vkd3d just imports the host pointer); remaps let go via title_memory_freeing.
- vkd3d-proton/0003 — CreatePipelineLibrary with a non-null zero-length blob = empty library (native D3D12 accepts it; VIctory's library was refused, so no pipelines were kept between runs).
- victory/0007 — in-place views: accept runs of consecutive committed RW regions (the page pool maps each 64 KiB page as its own view); diagnostics for refusals and the pipeline library.
- victory/0008 — VICTORY_EARLY=0: no title pipeline started at creation; 1,500 early pipelines stayed alive and pushed swap past 12 GB on the phone.
- turnip/0003 — VK_KHR_fragment_shader_barycentric via ir3 lowering ((1-i-j,i,j) weights; per-vertex values by interpolating at constant corners): 4,638 of 4,648 barycentric PS compile offline; phone probe PASS identical to PC.
