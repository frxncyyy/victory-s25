# Phone graphics stack on this PC: RAZDA victory.exe (own copy) -> our vkd3d-proton (victory-s25, win64) -> DXVK 3.1.1 dxgi
# -> AMD Vulkan, with the phone container's env (GameNative container 1002), the phone shader store (wave64, non-RDNA,
# 1M views) and vkd3d told to behave as on Turnip/Adreno 830 (VKD3D_EMULATE_DRIVER=turnip, phone-missing extensions
# disabled, 64-lane waves unless a shader asks for 32, one queue). Takes the GPU lock work\pc_gpu.lock, feeds A presses (prologue recipe), captures frames,
# samples memory, kills only the victory.exe it started after -Seconds (<= 600). Everything it writes stays in work\phonestack.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pc_phonestack.ps1 [-Seconds 600] [-Label x]
#        [-Native] (same exe/env on Windows' own D3D12+DXGI, for A/B)  [-NoEmulate] (vkd3d without the Turnip emulation)
#        [-Vkd3dConfig breadcrumbs] (added to VKD3D_CONFIG)  [-Set 'VICTORY_X=1;Y=2']  [-Extra @{VICTORY_X='1'}] [-Frames '2500,3500,...'] [-NoKeys] 
#        [-Bin bin-trace] (DLL folder under work\phonestack; bin-trace = vkd3d with breadcrumbs, build_vkd3d_trace.sh)
param([int]$Seconds = 600, [string]$Label = 'phone', [switch]$Native, [switch]$NoEmulate, [switch]$NoKeys,
      [hashtable]$Extra = @{}, [string]$Vkd3dConfig = '', [string]$Set = '', [string]$Bin = '', [string]$Frames = '2500,3500,4500,5500,6500,7500,9000')
$ErrorActionPreference = 'Stop'
# DISABLED 2026-11-28: every vkd3d run here lost the GPU device 2-4 min into 3D and leaked ~40 GB of driver memory
# that only a reboot frees; the PC then hung (hard reset 00:44). Do not run it again unless the device loss is fixed
# and scripts\pc_guard.ps1 plus a watchdog guard the run. Set $env:PHONESTACK_I_KNOW=1 to override.
if ($env:PHONESTACK_I_KNOW -ne '1') { 'pc_phonestack.ps1 is disabled (PC hang 2026-11-28, driver memory leak on device loss)'; exit 1 }
& powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\pc_guard.ps1"; if ($LASTEXITCODE -ne 0) { exit 1 }
if ($Seconds -gt 600) { $Seconds = 600 }
$work = 'C:\Users\Pluto\Documents\work'; $stack = "$work\phonestack"
$bin = if ($Bin) { "$stack\$Bin" } elseif ($Native) { "$stack\bin-native" } else { "$stack\bin" }
$lock = "$work\pc_gpu.lock"
$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$out = "$stack\runs\${ts}_$Label"; New-Item -ItemType Directory -Force "$out\cap" | Out-Null
$keys = "$work\pc_keys_b.txt"

# Vulkan extensions vkd3d-proton can use (its optional_device_extensions) or the AMD 890M driver 26.11.2 has, that the
# phone's vkd3d does not see (Banners Turnip A8xx through Proton 11 winevulkan, ccc\logs\vkprobe_banners.txt), minus the
# two our Turnip patches add (0002 external_memory_host, 0003 fragment_shader_barycentric) and non-D3D12 ones (video).
# The AMD driver gives victory.exe VK_EXT_device_generated_commands (vkd3d's ExecuteIndirect fast path) though vulkaninfo
# does not list it; the phone has none.
$disable = 'VK_AMDX_dense_geometry_format,VK_AMD_anti_lag,VK_AMD_device_coherent_memory,VK_AMD_draw_indirect_count,VK_AMD_gpu_shader_half_float,VK_AMD_gpu_shader_int16,VK_AMD_memory_overallocation_behavior,VK_AMD_mixed_attachment_samples,VK_AMD_shader_ballot,VK_AMD_shader_core_properties,VK_AMD_shader_core_properties2,VK_AMD_shader_early_and_late_fragment_tests,VK_AMD_shader_explicit_vertex_parameter,VK_AMD_shader_image_load_store_lod,VK_AMD_shader_info,VK_AMD_shader_trinary_minmax,VK_EXT_cooperative_matrix_maintenance1,VK_EXT_depth_bias_control,VK_EXT_depth_range_unrestricted,VK_EXT_descriptor_heap,VK_EXT_device_fault,VK_EXT_device_generated_commands,VK_EXT_fragment_shader_interlock,VK_EXT_frame_boundary,VK_EXT_image_sliced_view_of_3d,VK_EXT_image_tiling_control,VK_EXT_memory_priority,VK_EXT_pageable_device_local_memory,VK_EXT_pipeline_library_group_handles,VK_EXT_post_depth_coverage,VK_EXT_present_mode_fifo_latest_ready,VK_EXT_present_timing,VK_EXT_ray_tracing_invocation_reorder,VK_EXT_shader_atomic_float2,VK_EXT_shader_float8,VK_EXT_shader_long_vector,VK_EXT_shader_object,VK_EXT_ycbcr_image_arrays,VK_GOOGLE_user_type,VK_KHR_cooperative_matrix,VK_KHR_copy_memory_indirect,VK_KHR_depth_clamp_zero_one,VK_KHR_device_address_commands,VK_KHR_device_fault,VK_KHR_maintenance10,VK_KHR_maintenance11,VK_KHR_maintenance7,VK_KHR_maintenance8,VK_KHR_maintenance9,VK_KHR_opacity_micromap,VK_KHR_pipeline_binary,VK_KHR_pipeline_library_group_handles,VK_KHR_present_id2,VK_KHR_present_mode_fifo_latest_ready,VK_KHR_present_wait2,VK_KHR_ray_tracing_pipeline,VK_KHR_ray_tracing_position_fetch,VK_KHR_robustness2,VK_KHR_shader_abort,VK_KHR_shader_bfloat16,VK_KHR_shader_constant_data,VK_KHR_shader_fma,VK_KHR_shader_untyped_pointers,VK_KHR_unified_image_layouts,VK_MESA_image_alignment_control,VK_NVX_binary_import,VK_NVX_image_view_handle,VK_NV_cooperative_matrix2,VK_NV_device_diagnostic_checkpoints,VK_NV_low_latency2,VK_NV_memory_decompression,VK_NV_optical_flow,VK_NV_raw_access_chains,VK_NV_ray_tracing_invocation_reorder,VK_NV_shader_atomic_float16_vector,VK_NV_shader_sm_builtins,VK_NV_shader_subgroup_partitioned,VK_VALVE_buffer_device_address_allocation_alignment,VK_VALVE_shader_mixed_float_dot_product'

# Phone container 1002 env (as given, without VICTORY_SHOW_AFTER), plus store/data/cache dirs of this stack.
$envs = [ordered]@{
  VICTORY_GAME_DIR='C:\Users\Pluto\Documents\ccc'; VICTORY_CACHE_DIR="$stack\vcache"; VICTORY_DATA_DIR="$stack\vdata"
  VICTORY_HOST_VIEWS='1000000'; VICTORY_RAW_VIEWS='0'; VICTORY_HOST_WAVE='64'; VICTORY_HOST_RDNA='0'
  VICTORY_CARD_AWAKE='0'; VICTORY_CARD_BUFFERS='0'; VICTORY_CARD_ROOM_FOR_TARGETS_MB='1024'; VICTORY_EARLY='0'
  VICTORY_IDLE_LISTS='64'; VICTORY_IDLE_LISTS_MB='64'; VICTORY_INPLACE='1'; VICTORY_INPLACE_VIEWS='1'; VICTORY_KEEP_FREED='0'
  VICTORY_LATE_WAIT_LISTS='64'; VICTORY_MEMORY_CARD_MB='128'; VICTORY_OUTPUT='1280x720'; VICTORY_PIPELINE_LOWEST='0'
  VICTORY_PIPELINE_SLOW='0'; VICTORY_RESIDENCY='1'; VICTORY_RESIDENCY_LIMITED='1'; VICTORY_RIPE_BLOCKS='2'
  VICTORY_SNAPSHOT_POOL='8'; VICTORY_SUBMIT_DEPTH='16'; VICTORY_TEXTURE_BUDGET_MB='1024'; VICTORY_TEXTURE_KEEP='0'
  VICTORY_TEXTURE_MAX='512'; VICTORY_TEXTURE_ROOM_PERCENT='50'; VICTORY_TEXTURE_STAGE_MB='48'; VICTORY_UPSCALER='6'
  VICTORY_WINDOW_BUDGET_MB='768'; VICTORY_WINDOW_KB='256'; VICTORY_WINDOW_TAILS='1'; VICTORY_AMBIENT='0.8'
  VICTORY_TEXTURE_NO_WAIT='1'; VICTORY_RELAY='2'; VICTORY_WIDE_BACK='1'; VICTORY_CARD_REHASH_RUNS='1'; VICTORY_JOIN_COPIES='1'
  VICTORY_INDIRECT_WINDOW='1'; VICTORY_RELAY_COPY='1'; VICTORY_CARD_STEPS='2'; VICTORY_INDIRECT_BATCH='2'
  VICTORY_MAP_THREADS='1'; VICTORY_TITLE_PRIORITIES='0'; VKD3D_FEATURE_LEVEL='12_2'
  VICTORY_KEY_FILE=$keys; VICTORY_CAPTURE="$out\cap"; VICTORY_CAPTURE_FRAMES=$Frames
}
if (-not $Native) {
  $envs.VKD3D_DEBUG = 'warn'; $envs.VKD3D_LOG_FILE = "$out\vkd3d.log"; $envs.VKD3D_SHADER_CACHE_PATH = "$stack\vkd3d-cache"
  $envs.DXVK_LOG_PATH = $out; $envs.DXVK_LOG_LEVEL = 'info'
  if (-not $NoEmulate) {
    $envs.VKD3D_EMULATE_DRIVER = 'turnip'                      # vkd3d's Turnip/Qualcomm code paths, no fp64 (vkd3d ed78170+4cb213b)
    $envs.VKD3D_DISABLE_EXTENSIONS = $disable
    $envs.VKD3D_CONFIG = 'single_queue'  # Turnip: one VkQueue (wave64 choice: part of VKD3D_EMULATE_DRIVER)
    $envs.DXVK_CONFIG = 'dxgi.customVendorId=5143;dxgi.maxDeviceMemory=8334'  # adapter as on the phone (Qualcomm, 8334 MB)
  }
}
if ($Vkd3dConfig) { $envs.VKD3D_CONFIG = (@($envs.VKD3D_CONFIG, $Vkd3dConfig) | Where-Object { $_ }) -join ',' }
# -Set 'A=1;B=2': extra env from the command line (-File cannot pass a hashtable).
foreach ($kv in ($Set -split ';' | Where-Object { $_ })) { $n, $v = $kv -split '=', 2; $envs[$n] = $v }
foreach ($k in $Extra.GetEnumerator()) { $envs[$k.Key] = $k.Value }

if (-not (Test-Path "$bin\victory.exe")) { throw "missing $bin\victory.exe" }
try { New-Item -ItemType Directory -Path $lock -ErrorAction Stop | Out-Null } catch { "GPU lock $lock held by the other agent: not started"; Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue; exit 2 }
try {
  Set-Content -Path $keys -Value $null -NoNewline
  Get-ChildItem Env: | Where-Object { $_.Name -like 'VICTORY_*' -or $_.Name -like 'VKD3D_*' -or $_.Name -like 'DXVK_*' } | ForEach-Object { Remove-Item "Env:$($_.Name)" }
  foreach ($k in $envs.GetEnumerator()) { Set-Item "Env:$($k.Key)" $k.Value }
  $envs.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content "$out\env.txt"
  Get-ChildItem $bin -File | ForEach-Object { "$($_.Name) $((Get-FileHash $_.FullName -Algorithm SHA256).Hash)" } | Set-Content "$out\bin_sha256.txt"
  $p = Start-Process -FilePath "$bin\victory.exe" -ArgumentList @('run', 'C:\Users\Pluto\Documents\ccc\game_scarlett_master.exe', '--execute', '--console', 'series-s') `
    -WorkingDirectory $stack -RedirectStandardOutput "$out\victory.log" -RedirectStandardError "$out\victory.err" -PassThru
  "pid $($p.Id) out $out"
  $csv = "$out\mem.csv"; "t_s,private_mb,working_set_mb,gpu_dedicated_mb,gpu_shared_mb" | Set-Content $csv
  $t0 = Get-Date; $peak = 0; $nextKey = 40
  while (-not $p.HasExited -and ((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
    Start-Sleep 5; $p.Refresh(); $t = ((Get-Date) - $t0).TotalSeconds
    # Prologue recipe: from 40 s an A press (600 ms) every 15 s for 3 min, then a 20 s hold every 60 s.
    if (-not $NoKeys -and $t -ge $nextKey) {
      if ($nextKey -lt 220) { Add-Content $keys 'Enter 600'; $nextKey += 15 } else { Add-Content $keys 'Enter 20000'; $nextKey += 60 }
    }
    $gpu = Get-Counter -ErrorAction SilentlyContinue "\GPU Process Memory(pid_$($p.Id)*)\Dedicated Usage","\GPU Process Memory(pid_$($p.Id)*)\Shared Usage"
    $ded = 0; $sh = 0; if ($gpu) { foreach ($s in $gpu.CounterSamples) { if ($s.Path -like '*dedicated*') { $ded += $s.CookedValue } else { $sh += $s.CookedValue } } }
    $priv = [math]::Round($p.PrivateMemorySize64/1MB); $peak = [math]::Max($peak, $priv)
    "{0},{1},{2},{3},{4}" -f [int]$t, $priv, [math]::Round($p.WorkingSet64/1MB), [math]::Round($ded/1MB), [math]::Round($sh/1MB) | Add-Content $csv
  }
  # Our process tree only (victory.exe starts pipeline worker processes): children first, by PID.
  $tree = @($p.Id); $i = 0
  while ($i -lt $tree.Count) { $tree += @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($tree[$i])" | ForEach-Object { [int]$_.ProcessId }); $i++ }
  if (-not $p.HasExited) { "killed after $Seconds s" } else { "exited $($p.ExitCode)" }
  [array]::Reverse($tree); foreach ($id in $tree) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
  $p.WaitForExit(15000) | Out-Null
  "peak private MB: $peak"
} finally {
  Remove-Item $lock -Force -ErrorAction SilentlyContinue
  Get-ChildItem Env: | Where-Object { $_.Name -like 'VICTORY_*' -or $_.Name -like 'VKD3D_*' -or $_.Name -like 'DXVK_*' } | ForEach-Object { Remove-Item "Env:$($_.Name)" }
}
"out: $out"
