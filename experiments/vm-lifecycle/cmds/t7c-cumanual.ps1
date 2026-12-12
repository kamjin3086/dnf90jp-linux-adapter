$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
$lines='{"id":"1","command":"diagnostics"}','{"id":"2","command":"listRoots","args":{}}'
$out = ($lines -join "`n") + "`n" | & $h 2>&1 | Select-Object -First 4 | Out-String
Set-Content -Path $env:TEMP\cu3.txt -Value $out -Encoding UTF8
curl.exe -s -T $env:TEMP\cu3.txt http://10.0.2.2:8080/put/cumanual.txt | Out-Null
$out.Substring(0,[Math]::Min(300,$out.Length))
