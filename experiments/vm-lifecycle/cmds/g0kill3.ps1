taskkill /PID 11620 /F
taskkill /PID 11884 /F
Start-Sleep 3
tasklist | Select-String "ARADServer|arad-control"
