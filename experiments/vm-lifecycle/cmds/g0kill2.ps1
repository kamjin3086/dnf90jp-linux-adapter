foreach($i in 11620,11884){ try{ Stop-Process -Id $i -Force -EA Stop; "killed $i" } catch { "fail $i : " + $_.Exception.Message } }
Get-Process ARADServer,arad-control -EA SilentlyContinue | ForEach-Object { "still: " + $_.Id + " " + $_.Name }
