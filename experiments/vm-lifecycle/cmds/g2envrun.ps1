$p=(Get-Process arad_client_starter -EA SilentlyContinue | Select -First 1)
if(-not $p){ "starter not running"; exit }
"starter pid " + $p.Id
& C:\Users\alt\EXP\agent\envdump3.ps1 -ProcId $p.Id
