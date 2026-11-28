# PC reference run with the RAZDA4A-XEN port (own PC-GPU shader store, the phone's save = straight to the prologue),
# to measure PC fps. Phone-like output (1280x720, title's own upscaler: FSR at 720p divides by zero / FSR4 device-removed).
# -More adds/overrides env (e.g. @{VICTORY_BVH_BUILDER='1'}); -CommitFloorGB lowers the watchdog's commit floor (default 8).
param([int]$Seconds = 600, [string]$Label = 'razda', [double]$CommitFloorGB = 8, [double]$RamFloorGB = 4, [hashtable]$More = @{})
$extra = @{
  CACHE = 'C:\Users\Pluto\Documents\work\vcache-razda-pc'; DATA = 'C:\Users\Pluto\Documents\work\vdata-phone'
  VICTORY_KEY_FILE = 'C:\Users\Pluto\Documents\work\pc_keys.txt'; VICTORY_OUTPUT = '1280x720'; VICTORY_UPSCALER = '6'
  VICTORY_CAPTURE = 'C:\Users\Pluto\Documents\work\pccap-razda'; VICTORY_CAPTURE_FRAMES = '2500,3500,4500,5500,6500,7500,9000,11000' }
foreach ($k in $More.Keys) { $extra[$k] = $More[$k] }
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Label $Label -CommitFloorGB $CommitFloorGB -RamFloorGB $RamFloorGB -Exe 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory.exe' -Extra $extra
