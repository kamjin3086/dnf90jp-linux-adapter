"sslkey: " + (Get-Item C:\Users\alt\sslkey.log -EA SilentlyContinue | ForEach-Object Length)
Get-ChildItem C:\Users\alt\EXP -Recurse -Include "desktop-*.log","control*.log","launcher*.log" -EA SilentlyContinue | Sort LastWriteTime -Desc | Select -First 5 | ForEach-Object { $_.FullName + "|" + $_.Length }
$d="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog"
foreach($n in @("client-1.log","client-1-bridge.log","login.log","game.log")){ if(Test-Path "$d\$n"){ curl.exe -s -T "$d\$n" "http://10.0.2.2:8080/put/g0-$n" | Out-Null } }
if(Test-Path C:\Users\alt\sslkey.log){ curl.exe -s -T C:\Users\alt\sslkey.log http://10.0.2.2:8080/put/g0-sslkey.log | Out-Null }
"sent"
