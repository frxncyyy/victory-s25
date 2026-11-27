# PC reference run with the RAZDA4A-XEN port (own PC-GPU shader store, the phone's save = straight to the prologue),
# to measure PC fps. PC-native host settings (no phone memory profile).
param([int]$Seconds = 600)
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Label razda -Exe 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory.exe' -Extra @{
  CACHE = 'C:\Users\Pluto\Documents\work\vcache-razda-pc'; DATA = 'C:\Users\Pluto\Documents\work\vdata-phone'
  VICTORY_KEY_FILE = 'C:\Users\Pluto\Documents\work\pc_keys.txt' }
