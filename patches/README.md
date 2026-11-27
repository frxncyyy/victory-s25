# Patches (one line each: why)

## vkd3d-proton (base v3.1 4522cc1a, branch victory-s25)
- `0001-Mesh-shaders-without-barycentrics...patch` — Turnip A8xx has VK_EXT_mesh_shader (compute emulation) but no fragment barycentrics; vkd3d-proton 3.1 disables mesh shaders globally in that case (UE5 workaround). Adds env `VKD3D_MESH_WITHOUT_BARYCENTRICS=1` and profiles for victory.exe / d3d12probe.exe.

## VIctory-Belobug-AMD (base 4eb6cfd, branch victory-s25 in work/victory)
- `0001-VICTORY_HOST_VIEWS...patch` — lets the PC translate the shader store with the phone's key (vkd3d-proton heap 1,000,000 views, no raw twins) instead of probing the PC's AMD GPU; the phone sets the same value at run time.
