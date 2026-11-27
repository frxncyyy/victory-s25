# Stock PC run (play.ps1 defaults, native AMD shader store), from the phone's save (prologue), A presses via key file,
# frames captured. Baseline for "what the fork does on this PC".
param([int]$Seconds = 600, [string]$Label = 'stock', [hashtable]$More = @{})
$k = 'C:\Users\Pluto\Documents\work\pc_keys.txt'
$x = @{ DATA = 'C:\Users\Pluto\Documents\work\vdata-phone'; VICTORY_KEY_FILE = $k;
        VICTORY_CAPTURE = 'C:\Users\Pluto\Documents\work\pccap'; VICTORY_CAPTURE_FRAMES = '1500,2000,2500,3000,4000,5000,6000,8000' }
foreach ($e in $More.GetEnumerator()) { $x[$e.Key] = $e.Value }
& "$PSScriptRoot\pc_run.ps1" -Seconds $Seconds -Label $Label -Extra $x
