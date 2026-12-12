foreach($p in "ARAD","arad_client_starter","ARADServer","arad-launcher-gui"){ taskkill /IM $p.exe /F 2>&1 | Out-Null }
Start-Sleep 6
foreach($p in "arad-control","arad-login","arad-game"){ taskkill /IM $p.exe /F 2>&1 | Out-Null }
Start-Sleep 2
Remove-Item "C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\launcher.log" -EA SilentlyContinue
Remove-Item C:\Users\alt\sslkey.log -EA SilentlyContinue
$env:SSLKEYLOGFILE="C:\Users\alt\sslkey.log"
$env:GODEBUG="http2debug=1"
Start-Process "C:\Users\alt\EXP\AradServer\启动器\ARADServer.exe" -WorkingDirectory "C:\Users\alt\EXP\AradServer\启动器"
"gui started " + (Get-Date -Format s)
