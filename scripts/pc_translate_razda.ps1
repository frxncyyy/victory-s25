# Translate the whole shader store with the RAZDA build for the phone's host key (wave64, non-RDNA, 1M views).
Get-ChildItem Env: | Where-Object Name -like 'VICTORY_*' | ForEach-Object { Remove-Item "Env:$($_.Name)" }
$env:VICTORY_GAME_DIR = 'C:\Users\Pluto\Documents\ccc'
$env:VICTORY_CACHE_DIR = 'C:\Users\Pluto\Documents\work\vcache-razda'
$env:VICTORY_DATA_DIR = 'C:\Users\Pluto\Documents\work\vdata-phone'
$env:VICTORY_HOST_VIEWS = '1000000'; $env:VICTORY_RAW_VIEWS = '0'; $env:VICTORY_HOST_WAVE = '64'; $env:VICTORY_HOST_RDNA = '0'
New-Item -ItemType Directory -Force $env:VICTORY_CACHE_DIR | Out-Null
& 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory.exe' shaders 'C:\Users\Pluto\Documents\ccc' 2>&1 | Select-Object -Last 15
