# PC comparison run for the dark face / dark interior (user request 11:20): same title, same phone save, on the PC GPU.
#   -Mode phone    : the phone's M11 env exactly (configs/pc_env_phone_M11.txt), exe victory-int2.exe, phone-key shader
#                    store (HOST_WAVE=64, HOST_RDNA=0 as on the Adreno) -> shows whether the darkness is our settings/
#                    translation (dark on PC too) or the Turnip/phone path (lit on PC).
#   -Mode baseline : upstream RAZDA4A-XEN launcher defaults (configs/pc_env_upstream_baseline.txt), exe victory.exe, PC-key store.
# Keys: write "Enter 20000" etc. to work\pc_keys.txt (scripts/pc_keys.sh). Captures: work\pccap-<mode>\frame-N.png.
param([ValidateSet('phone','baseline')][string]$Mode = 'phone', [int]$Seconds = 900, [double]$RamFloorGB = 0.4, [double]$CommitFloorGB = 2, [string]$Add = '', [switch]$SkipShaders, [string]$Tag = '', [switch]$NoMemWatchdog, [string]$ExeName = '', [string]$CacheDir = '')
$w = 'C:\Users\Pluto\Documents\work'; $root = Split-Path $PSScriptRoot -Parent
if ($Mode -eq 'phone') {
  $exe = "$w\razda-dev\target\diag\victory-int2.exe"; $envf = "$root\configs\pc_env_phone_M11.txt"; $cache = "$w\vcache-razda-nd-int2"
  $more = @{ VICTORY_HOST_WAVE = '64'; VICTORY_HOST_RDNA = '0' }
} else {
  $exe = "$w\razda-dev\target\diag\victory.exe"; $envf = "$root\configs\pc_env_upstream_baseline.txt"; $cache = "$w\vcache-razda-pc-up"
  $more = @{}
}
if ($CacheDir) { $cache = $CacheDir }
$cap ="$w\pccap-$Mode"; New-Item -ItemType Directory -Force $cap, $cache | Out-Null; Remove-Item "$cap\*" -ErrorAction SilentlyContinue
Set-Content "$w\pc_keys.txt" '' -NoNewline
$frames = (@(2000, 4000, 6000, 8000) + (18..40 | ForEach-Object { $_ * 500 })) -join ','
$extra = @{ CACHE = $cache; DATA = "$w\vdata-phone"; VICTORY_KEY_FILE = "$w\pc_keys.txt"; VICTORY_CAPTURE = $cap; VICTORY_CAPTURE_FRAMES = $frames;
  VICTORY_FRAME_TIMES_FILE = "$cap\frametimes.csv" }
if ($ExeName) { $exe = "$w\razda-dev\target\diag\$ExeName" }
foreach ($k in $more.Keys) { $extra[$k] = $more[$k] }
# -Add 'K=V;K=V': one-variable tests on top of the mode's env (also used for the shader pass).
foreach ($kv in ($Add -split ';' | Where-Object { $_ -match '=' })) { $k, $v = $kv -split '=', 2; $extra[$k.Trim()] = $v.Trim(); $more[$k.Trim()] = $v.Trim() }

if (-not $SkipShaders) {
# 1) shader store for exactly this env (hits = seconds; misses = full translation ~3-5 min), guarded, below-normal priority.
& powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\pc_guard.ps1"
if ($LASTEXITCODE -ne 0) { "not started (pc_guard)"; exit 1 }
Get-ChildItem Env: | Where-Object Name -like 'VICTORY_*' | ForEach-Object { Remove-Item "Env:$($_.Name)" }
foreach ($l in Get-Content $envf) { if ($l -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') { Set-Item "Env:$($Matches[1])" $Matches[2] } }
foreach ($k in $more.Keys) { Set-Item "Env:$k" $more[$k] }
$env:VICTORY_GAME_DIR = $root; $env:VICTORY_CACHE_DIR = $cache; $env:VICTORY_DATA_DIR = "$w\vdata-phone"
$t = Get-Date
$p = Start-Process -FilePath $exe -ArgumentList 'shaders', $root -PassThru -NoNewWindow -RedirectStandardOutput "$cache\..\pc_compare_$Mode.shaders.out" -RedirectStandardError "$cache\..\pc_compare_$Mode.shaders.err"
$p.PriorityClass = 'BelowNormal'; $p.WaitForExit()
"shaders: exit $($p.ExitCode) in {0:N0} s" -f ((Get-Date) - $t).TotalSeconds; Get-Content "$cache\..\pc_compare_$Mode.shaders.out" -Tail 3
Get-ChildItem Env: | Where-Object Name -like 'VICTORY_*' | ForEach-Object { Remove-Item "Env:$($_.Name)" }
}

# 2) the run (pc_run.ps1 watchdog; floors lowered after the 32 GB page file, 11:21).
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Label ("cmp-$Mode" + ($(if ($Tag) { "-$Tag" } elseif ($Add) { "-" + (($Add -replace "VICTORY_","" -replace "[^A-Za-z0-9=._-]","_")).Substring(0, [math]::Min(40, ($Add -replace "VICTORY_","").Length)) } else { "" }))) -Exe $exe -NoBase -EnvFile $envf -Extra $extra -CommitFloorGB $CommitFloorGB -RamFloorGB $RamFloorGB -NoMemWatchdog:$NoMemWatchdog
