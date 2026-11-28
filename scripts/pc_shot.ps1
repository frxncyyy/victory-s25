# Bring the PC game window (process name, e.g. victory-ivf3) to x=1700,y=150 on top and save a screenshot of it.
# Usage: pc_shot.ps1 <process> [out.png]   Prints the window title (fps, ms/frame, draws).
param([string]$Proc = 'victory', [string]$Out = '')
Add-Type -AssemblyName System.Drawing
if (-not ('PcShotW' -as [type])) {
  Add-Type @"
using System; using System.Runtime.InteropServices;
public class PcShotW { [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); }
"@
}
$p = Get-Process $Proc -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { "not running"; exit 1 }
$h = $p.MainWindowHandle
[void][PcShotW]::SetWindowPos($h, [IntPtr](-1), 1700, 150, 1296, 759, 0x0040)
[void][PcShotW]::SetWindowPos($h, [IntPtr](-2), 1700, 150, 1296, 759, 0x0040)
[void][PcShotW]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 400
if ($Out) {
  $b = New-Object System.Drawing.Bitmap 1180, 759; $g = [System.Drawing.Graphics]::FromImage($b)
  $g.CopyFromScreen(1700, 150, 0, 0, $b.Size); $b.Save($Out); $g.Dispose(); $b.Dispose()
}
$p.MainWindowTitle
