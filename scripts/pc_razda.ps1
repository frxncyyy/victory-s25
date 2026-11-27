# PC reference run with the RAZDA4A-XEN port (own PC-GPU shader store, the phone's save = straight to the prologue),
# to measure PC fps. Phone-like output (1280x720, title's own upscaler: FSR at 720p divides by zero / FSR4 device-removed).
param([int]$Seconds = 600, [string]$Label = 'razda')
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Label $Label -Exe 'C:\Users\Pluto\Documents\work\razda-dev\target\diag\victory.exe' -Extra @{
  CACHE = 'C:\Users\Pluto\Documents\work\vcache-razda-pc'; DATA = 'C:\Users\Pluto\Documents\work\vdata-phone'
  VICTORY_KEY_FILE = 'C:\Users\Pluto\Documents\work\pc_keys.txt'; VICTORY_OUTPUT = '1280x720'; VICTORY_UPSCALER = '6'
  VICTORY_CAPTURE = 'C:\Users\Pluto\Documents\work\pccap-razda'; VICTORY_CAPTURE_FRAMES = '2500,3500,4500,5500,6500,7500,9000,11000' }
