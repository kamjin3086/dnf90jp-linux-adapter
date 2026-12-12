[Environment]::SetEnvironmentVariable("SSLKEYLOGFILE","C:\Users\alt\sslkey.log","User")
Remove-Item C:\Users\alt\sslkey.log -EA SilentlyContinue
"env set: " + [Environment]::GetEnvironmentVariable("SSLKEYLOGFILE","User")
"--- stop stack:"
taskkill /IM ARAD.exe /F 2>&1 | Out-Null
taskkill /IM arad_client_starter.exe /F 2>&1 | Out-Null
taskkill /IM ARADServer.exe /F 2>&1 | Out-Null
taskkill /IM arad-launcher-gui.exe /F 2>&1 | Out-Null
Start-Sleep 8
taskkill /IM arad-control.exe /F 2>&1 | Out-Null
taskkill /IM arad-login.exe /F 2>&1 | Out-Null
taskkill /IM arad-game.exe /F 2>&1 | Out-Null
Start-Sleep 3
"procs left: " + ((Get-Process arad*,ARAD* -EA SilentlyContinue | ForEach-Object {$_.Name}) -join ',')
