# Save a PNG of the PC's primary screen every $Every seconds while victory.exe runs (PC reference frames).
param([int]$Every = 20, [string]$Out = 'C:\Users\Pluto\Documents\work\pccap')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
while (Get-Process victory -ErrorAction SilentlyContinue) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $bmp.Save("$Out\desk_$(Get-Date -Format HHmmss).png", [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose(); Start-Sleep -Seconds $Every
}
