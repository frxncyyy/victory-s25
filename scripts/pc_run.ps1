# Run VIctory natively on this PC (reference images, memory profile). Bounded: kills the game after -Seconds.
# Usage: pwsh scripts\pc_run.ps1 -Seconds 300 [-Phone] [-Extra @{VICTORY_X='1'}]
param([int]$Seconds = 240, [switch]$Phone, [hashtable]$Extra = @{}, [string]$Label = "pc", [string]$Exe = 'C:\Users\Pluto\Documents\work\victory\target\diag\victory.exe', [double]$CommitFloorGB = 8, [double]$RamFloorGB = 4, [string]$EnvFile = '', [switch]$NoBase, [switch]$NoMemWatchdog)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$out = Join-Path $root "logs\pcrun_${ts}_$Label"; New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem Env: | Where-Object Name -like 'VICTORY_*' | ForEach-Object { Remove-Item "Env:$($_.Name)" }
$env:VICTORY_GAME_DIR = $root
$env:VICTORY_CACHE_DIR = if ($Extra.ContainsKey('CACHE')) { $Extra['CACHE'] } else { 'C:\Users\Pluto\Documents\work\vcache' }; $Extra.Remove('CACHE')
$env:VICTORY_DATA_DIR = if ($Extra.ContainsKey('DATA')) { $Extra['DATA'] } else { 'C:\Users\Pluto\Documents\work\vdata' }; $Extra.Remove('DATA')
$base = @{ VICTORY_TEXTURE_NO_WAIT='1'; VICTORY_RELAY='2'; VICTORY_WIDE_BACK='1'; VICTORY_CARD_REHASH_RUNS='1'; VICTORY_JOIN_COPIES='1';
  VICTORY_INDIRECT_WINDOW='1'; VICTORY_RELAY_COPY='1'; VICTORY_CARD_STEPS='2'; VICTORY_INDIRECT_BATCH='2'; VICTORY_MAP_THREADS='1';
  VICTORY_TITLE_PRIORITIES='0'; VICTORY_CARD_AWAKE='0'; VICTORY_SHOW_AFTER='1'; VICTORY_AMBIENT='0.8'; VICTORY_D3D12_DRED='light' }
if ($Phone) { foreach ($k in @{ VICTORY_KEEP_FREED='0'; VICTORY_TEXTURE_KEEP='0'; VICTORY_TEXTURE_MAX='512'; VICTORY_TEXTURE_BUDGET_MB='1024';
  VICTORY_TEXTURE_ROOM_PERCENT='50'; VICTORY_RIPE_BLOCKS='2'; VICTORY_WINDOW_KB='256'; VICTORY_WINDOW_TAILS='1'; VICTORY_WINDOW_BUDGET_MB='768';
  VICTORY_LATE_WAIT_LISTS='64'; VICTORY_SUBMIT_DEPTH='16'; VICTORY_SNAPSHOT_POOL='8'; VICTORY_RESIDENCY='1'; VICTORY_RESIDENCY_LIMITED='1';
  VICTORY_TEXTURE_STAGE_MB='48'; VICTORY_MEMORY_CARD_MB='256'; VICTORY_CARD_ROOM_FOR_TARGETS_MB='1024' }.GetEnumerator()) { $base[$k.Key] = $k.Value } }
# -NoBase: start from nothing (exact env from -EnvFile, lines KEY=VALUE; '#' comments), e.g. the phone container env.
if ($NoBase) { $base = @{} }
if ($EnvFile) { foreach ($l in Get-Content $EnvFile) { if ($l -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') { $base[$Matches[1]] = $Matches[2] } } }
foreach ($k in $Extra.GetEnumerator()) { $base[$k.Key] = $k.Value }
foreach ($k in $base.GetEnumerator()) { Set-Item "Env:$($k.Key)" $k.Value }
$base.GetEnumerator() | Sort-Object Key | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content "$out\env.txt"
$exe = $Exe
# Memory guard (scripts\pc_guard.ps1): refuse to start on a starved PC (the PC hung on 2026-11-28 after GPU-device-lost
# runs leaked driver memory). During the run a watchdog kills the game when memory gets low (below).
& powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\pc_guard.ps1" | Tee-Object -FilePath "$out\guard.txt"
if ($LASTEXITCODE -ne 0) { "not started (pc_guard)"; exit 1 }
$p = Start-Process -FilePath $exe -ArgumentList @('run', "$root\game_scarlett_master.exe", '--execute', '--console', 'series-s') `
  -WorkingDirectory 'C:\Users\Pluto\Documents\work' -RedirectStandardOutput "$out\victory.log" -RedirectStandardError "$out\victory.err" -PassThru
"pid $($p.Id)"
$csv = "$out\mem.csv"; "t_s,private_mb,working_set_mb,gpu_dedicated_mb,gpu_shared_mb" | Set-Content $csv
$t0 = Get-Date; $peak = 0
while (-not $p.HasExited -and ((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
  Start-Sleep 5; $p.Refresh()
  $gpu = Get-Counter -ErrorAction SilentlyContinue "\GPU Process Memory(pid_$($p.Id)*)\Dedicated Usage","\GPU Process Memory(pid_$($p.Id)*)\Shared Usage"
  $ded = 0; $sh = 0; if ($gpu) { foreach ($s in $gpu.CounterSamples) { if ($s.Path -like '*dedicated*') { $ded += $s.CookedValue } else { $sh += $s.CookedValue } } }
  $priv = [math]::Round($p.PrivateMemorySize64/1MB); $peak = [math]::Max($peak, $priv)
  "{0},{1},{2},{3},{4}" -f [int]((Get-Date) - $t0).TotalSeconds, $priv, [math]::Round($p.WorkingSet64/1MB), [math]::Round($ded/1MB), [math]::Round($sh/1MB) | Add-Content $csv
  # Watchdog: kill the game before the PC runs out of memory (RAM free < 4 GB, commit free < 8 GB, game private > 18 GB,
  # or the device is lost: "Istanza del dispositivo GPU sospesa"/0x887A0005 in the log -> it then grows without bound).
  $os = Get-CimInstance Win32_OperatingSystem
  $lost = Select-String -Path "$out\victory.err" -Pattern '0x887A0005|0x887A0006|device removed|DEVICE_REMOVED' -Quiet -ErrorAction SilentlyContinue
  # -NoMemWatchdog (user 12:04): only a lost device kills the run (the 2026-11-28 hang came from device-lost driver leaks).
  if ($lost -or (-not $NoMemWatchdog -and (($os.FreePhysicalMemory / 1MB) -lt $RamFloorGB -or ($os.FreeVirtualMemory / 1MB) -lt $CommitFloorGB -or $priv -gt 18432))) {
    Stop-Process -Id $p.Id -Force
    "WATCHDOG: killed (RAM free {0:N1} GB, commit free {1:N1} GB, private {2} MB, device lost {3})" -f ($os.FreePhysicalMemory/1MB), ($os.FreeVirtualMemory/1MB), $priv, [bool]$lost | Tee-Object -Append "$out\guard.txt"
    break
  }
}
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; "killed after $Seconds s" } else { "exited $($p.ExitCode)" }
"peak private MB: $peak"; "out: $out"
