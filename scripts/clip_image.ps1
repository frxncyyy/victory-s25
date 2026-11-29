# Puts an image file on the Windows clipboard (for pasting into Telegram Desktop). Run with powershell -STA.
param([string]$Path)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$img = [System.Drawing.Image]::FromFile((Resolve-Path $Path))
[System.Windows.Forms.Clipboard]::SetImage($img)
"clipboard image $($img.Width)x$($img.Height)"
