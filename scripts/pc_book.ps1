# PC run with the phone's shader store, the phone's save and phone host settings, recording the title's
# pipeline book (VICTORY_PIPELINE_BOOK=1) for `victory warm` on the phone; also gives PC reference frames.
param([int]$Seconds = 480)
$k = 'C:\Users\Pluto\Documents\work\pc_keys.txt'
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Phone -Label book -Extra @{
  CACHE = 'C:\Users\Pluto\Documents\work\vcache-phone2'; DATA = 'C:\Users\Pluto\Documents\work\vdata-phone'
  VICTORY_KEY_FILE = $k; VICTORY_PIPELINE_BOOK = '1'; VICTORY_HOST_VIEWS = '1000000'; VICTORY_RAW_VIEWS = '0'
  VICTORY_HOST_WAVE = '64'; VICTORY_HOST_RDNA = '0'; VICTORY_OUTPUT = '1280x720'; VICTORY_UPSCALER = '6'; VICTORY_CAPTURE = 'C:\Users\Pluto\Documents\work\pccap'; VICTORY_CAPTURE_FRAMES = '2500,3000,3500,4500,5500,6500,7500,9000,11000' }
