# PC memory guard. Run before ANY heavy PC job (game run, cargo/meson build, shader translation, WSL build).
# Why: on 2026-11-28 00:44 the PC hung and had to be hard-reset. ~40 GB of driver memory leaked by GPU-device-lost
# game runs (vkd3d phone stack on the Radeon 890M iGPU) was never released; heavy jobs on top exhausted memory.
# Exit 0 = OK to start, 1 = refuse. "hidden" = commit in use minus what all processes hold (driver/kernel memory):
# if it is large, the GPU driver is leaking and only a reboot frees it -> stop all PC GPU work and tell the user.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pc_guard.ps1 [-MinRamGB 6] [-MinCommitGB 12] [-MaxHiddenGB 15]
param([double]$MinRamGB = 6, [double]$MinCommitGB = 12, [double]$MaxHiddenGB = 15, [switch]$Quiet)
$os = Get-CimInstance Win32_OperatingSystem
$ram = $os.FreePhysicalMemory / 1MB
$commitFree = $os.FreeVirtualMemory / 1MB
$commitUsed = ($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB
$procs = (Get-CimInstance Win32_Process | Measure-Object -Property PageFileUsage -Sum).Sum / 1MB   # KB -> GB
$hidden = $commitUsed - $procs
$line = "pc_guard: RAM free {0:N1} GB, commit free {1:N1} GB, commit used {2:N1} GB, processes {3:N1} GB, hidden {4:N1} GB" -f $ram, $commitFree, $commitUsed, $procs, $hidden
$why = @()
if ($ram -lt $MinRamGB) { $why += "RAM free < $MinRamGB GB" }
if ($commitFree -lt $MinCommitGB) { $why += "commit free < $MinCommitGB GB" }
if ($hidden -gt $MaxHiddenGB) { $why += "hidden (driver) memory > $MaxHiddenGB GB: GPU driver leak, needs a reboot" }
if ($why.Count -gt 0) { Write-Output "$line -> REFUSED: $($why -join '; ')"; exit 1 }
if (-not $Quiet) { Write-Output "$line -> OK" }
exit 0
