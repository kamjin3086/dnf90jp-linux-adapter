$EXP="$env:USERPROFILE\EXP"
curl.exe -s -o "$EXP\e1snap.ps1" http://10.0.2.2:8080/serve/agent/e1snap.ps1
curl.exe -s -o "$EXP\e1watch.ps1" http://10.0.2.2:8080/serve/agent/e1watch.ps1
"arad procs before: " + ((Get-Process | Where-Object { $_.Name -match 'arad|ARAD' } | Measure-Object).Count)
& "$EXP\e1snap.ps1" E1-T0
