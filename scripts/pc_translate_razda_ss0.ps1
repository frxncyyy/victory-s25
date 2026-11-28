# Translate the shader store for the phone key + VICTORY_NO_DOUBLES=1 + VICTORY_SCALAR_SPLITS=0 (upstream RAZDA launcher
# default: no wave-wide widening of compute branches), with the exe that will run on the phone (victory-speed.exe).
& powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\pc_guard.ps1"
if ($LASTEXITCODE -ne 0) { "not started (pc_guard)"; exit 1 }
Get-ChildItem Env: | Where-Object Name -like 'VICTORY_*' | ForEach-Object { Remove-Item "Env:$($_.Name)" }
$env:VICTORY_GAME_DIR = 'C:\Users\Pluto\Documents\ccc'
$env:VICTORY_CACHE_DIR = 'C:\Users\Pluto\Documents\work\vcache-razda-nd-ss0'
$env:VICTORY_DATA_DIR = 'C:\Users\Pluto\Documents\work\vdata-phone'
$env:VICTORY_HOST_VIEWS = '1000000'; $env:VICTORY_RAW_VIEWS = '0'; $env:VICTORY_HOST_WAVE = '64'; $env:VICTORY_HOST_RDNA = '0'; $env:VICTORY_NO_DOUBLES = '1'
$env:VICTORY_SCALAR_SPLITS = '0'
New-Item -ItemType Directory -Force $env:VICTORY_CACHE_DIR | Out-Null
$p = Start-Process -FilePath 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory-speed.exe' -ArgumentList 'shaders','C:\Users\Pluto\Documents\ccc' -PassThru -NoNewWindow -RedirectStandardError "$env:VICTORY_CACHE_DIR\..\ss0_translate.err" -RedirectStandardOutput "$env:VICTORY_CACHE_DIR\..\ss0_translate.out"
$p.PriorityClass = 'BelowNormal'
$p.WaitForExit()
"exit $($p.ExitCode)"; Get-Content "$env:VICTORY_CACHE_DIR\..\ss0_translate.out" -Tail 8
