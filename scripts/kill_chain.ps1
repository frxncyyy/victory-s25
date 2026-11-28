# Stop chain scripts (logs/chain_*.sh) by name pattern given as the first argument, e.g. 'chain_q'.
# Lives in a file so its own command line does not contain the pattern (a -Command one-liner matched itself, 19:55).
param([string]$Name)
$pat = "logs/$Name\.sh"
Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match $pat -and $_.CommandLine -notmatch 'kill_chain' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force; "stopped $($_.ProcessId)" }
