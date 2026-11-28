# Run elevated. Sets C:\pagefile.sys to a fixed size (MB) so the PC reference run has commit headroom.
# Usage: set_pagefile.ps1 [-SizeMB 32768] | -Revert (back to system-managed). Result: logs\pagefile_result.txt
param([int]$SizeMB = 32768, [switch]$Revert)
$out = Join-Path (Split-Path $PSScriptRoot -Parent) 'logs\pagefile_result.txt'
try {
  $cs = Get-CimInstance Win32_ComputerSystem
  if ($Revert) {
    Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $true }
    "reverted to system-managed (takes full effect after reboot)" | Out-File $out -Encoding utf8
  } else {
    if ($cs.AutomaticManagedPagefile) { Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false } }
    $pf = Get-CimInstance Win32_PageFileSetting -Filter "Name='C:\\pagefile.sys'"
    if (-not $pf) { $pf = New-CimInstance -ClassName Win32_PageFileSetting -Property @{ Name = 'C:\pagefile.sys' } }
    Set-CimInstance -InputObject $pf -Property @{ InitialSize = [uint32]$SizeMB; MaximumSize = [uint32]$SizeMB }
    $os = Get-CimInstance Win32_OperatingSystem
    ("set C:\pagefile.sys to {0} MB fixed; commit limit now {1:N1} GB (if unchanged, it applies after a reboot)" -f $SizeMB, ($os.TotalVirtualMemorySize/1MB)) | Out-File $out -Encoding utf8
  }
} catch { "ERROR: $($_.Exception.Message)" | Out-File $out -Encoding utf8 }
