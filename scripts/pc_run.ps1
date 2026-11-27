# Run VIctory natively on this PC (reference images, memory profile). Bounded: kills the game after -Seconds.
# Usage: pwsh scripts\pc_run.ps1 -Seconds 300 [-Phone] [-Extra @{VICTORY_X='1'}]
param([int]$Seconds = 240, [switch]$Phone, [hashtable]$Extra = @{}, [string]$Label = "pc", [string]$Exe = 'C:\Users\Pluto\Documents\work\victory\target\diag\victory.exe')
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
foreach ($k in $Extra.GetEnumerator()) { $base[$k.Key] = $k.Value }
foreach ($k in $base.GetEnumerator()) { Set-Item "Env:$($k.Key)" $k.Value }
$base.GetEnumerator() | Sort-Object Key | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content "$out\env.txt"
$exe = $Exe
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
}
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; "killed after $Seconds s" } else { "exited $($p.ExitCode)" }
"peak private MB: $peak"; "out: $out"
