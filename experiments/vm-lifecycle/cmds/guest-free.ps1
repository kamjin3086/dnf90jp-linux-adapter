"before: free=" + [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB,1) + "GB"
taskkill /IM ARAD.exe /F 2>&1 | Select-Object -First 1
taskkill /IM arad_client_starter.exe /F 2>&1 | Select-Object -First 1
Start-Sleep 2
"after-client-kill: free=" + [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB,1) + "GB"
