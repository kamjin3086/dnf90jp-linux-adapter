Get-CimInstance Win32_Process | Where-Object {$_.Name -match "ARAD|arad"} | ForEach-Object { "$($_.ProcessId) $($_.Name) :: " + $_.CommandLine }
"windows:"
Get-Process | Where-Object {$_.MainWindowTitle -ne ""} | ForEach-Object { "WIN: " + $_.Id + " [" + $_.MainWindowTitle + "]" }
