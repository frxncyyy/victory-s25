# PC reference run with the RAZDA4A-XEN port (own PC-GPU shader store, PC save), to measure PC fps.
param([int]$Seconds = 420)
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Label razda -Exe 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory.exe' -Extra @{
  CACHE = 'C:\Users\Pluto\Documents\work\vcache-razda-pc'; VICTORY_KEY_FILE = 'C:\Users\Pluto\Documents\work\pc_keys.txt' }
