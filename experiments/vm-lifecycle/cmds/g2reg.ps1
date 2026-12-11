"eiphlpapi in system32: " + (Test-Path C:\Windows\System32\eiphlpapi.dll)
reg query "HKLM\SYSTEM\CurrentControlSet\Services\WinSock2\Parameters" /s 2>&1 | Select-String -Pattern "arad|bridge|eip" -Context 0,1 | Select -First 6
reg query "HKLM\SOFTWARE" /f "Arad" /s /k 2>&1 | Select -First 12
