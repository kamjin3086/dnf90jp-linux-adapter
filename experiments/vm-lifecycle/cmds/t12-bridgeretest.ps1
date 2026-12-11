$hdir='C:\Users\alt\.pi\agent\helpers\pi-computer-use'
Start-BitsTransfer http://10.0.2.2:8080/serve/vcruntime140.dll "$hdir\vcruntime140.dll"
"local=" + (Get-Item "$hdir\vcruntime140.dll").Length
$out = '{"protocolVersion":4,"id":"a","cmd":"diagnostics","args":{}}' | & "$hdir\windows-bridge.exe" 2>&1 | Out-String
"RC=$LASTEXITCODE"
"RESP=" + $out.Substring(0,[Math]::Min(600,$out.Length))
