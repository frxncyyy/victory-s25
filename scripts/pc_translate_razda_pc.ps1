# Translate the shader store with the RAZDA build for this PC's own GPU (for PC RAZDA reference runs).
Get-ChildItem Env: | Where-Object Name -like 'VICTORY_*' | ForEach-Object { Remove-Item "Env:$($_.Name)" }
$env:VICTORY_GAME_DIR = 'C:\Users\Pluto\Documents\ccc'
$env:VICTORY_CACHE_DIR = 'C:\Users\Pluto\Documents\work\vcache-razda-pc'
$env:VICTORY_DATA_DIR = 'C:\Users\Pluto\Documents\work\vdata'
New-Item -ItemType Directory -Force $env:VICTORY_CACHE_DIR | Out-Null
& 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory.exe' shaders 'C:\Users\Pluto\Documents\ccc' 2>&1 | Select-Object -Last 6
