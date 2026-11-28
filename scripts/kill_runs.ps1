# Kill every phone-experiment wrapper by FULL command line (Git Bash `ps` shows no args: killing by `ps | grep` silently
# failed on 2026-11-28 and stale experiment.sh tails ran stop.sh into the next runs = the M14-M16 "title deaths").
# Never matches a command line that mentions kill_runs (the caller's own shell).
$pat = 'phaseb_series|experiment\.sh|run_prologue|scripts/key\.sh'
$p = Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match $pat -and $_.CommandLine -notmatch 'kill_runs|chain_next' }
$p | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep 1
$left = Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match $pat -and $_.CommandLine -notmatch 'kill_runs|chain_next' }
"killed $(@($p).Count); left $(@($left).Count)"
