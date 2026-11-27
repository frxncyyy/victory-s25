# Patches (one line each: why)

## vkd3d-proton (base v3.1 4522cc1a, branch victory-s25)
- `0001-Mesh-shaders-without-barycentrics...patch` — Turnip A8xx has VK_EXT_mesh_shader (compute emulation) but no fragment barycentrics; vkd3d-proton 3.1 disables mesh shaders globally in that case (UE5 workaround). Adds env `VKD3D_MESH_WITHOUT_BARYCENTRICS=1` and profiles for victory.exe / d3d12probe.exe.
