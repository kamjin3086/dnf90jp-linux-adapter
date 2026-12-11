$ErrorActionPreference='Continue'
$d='C:\Users\alt\EXP\vcr'; New-Item -ItemType Directory -Force $d | Out-Null
if(-not (Test-Path "$d\vc.exe")){ Start-BitsTransfer http://10.0.2.2:8080/serve/vc_redist.x64.exe "$d\vc.exe" }
start-process msiexec -wait -argumentlist "/a $d\vc.exe /qn TARGETDIR=$d\x"
$cab = Get-ChildItem $d\x -Recurse -Filter *.cab | Select-Object -First 1
"cab=" + $cab.FullName
start-process cmd -wait -argumentlist "/c expand -F:* $($cab.FullName) $d\ex"
$dll = Get-ChildItem $d\ex -Recurse | Where-Object { $_.Name -ieq 'vcruntime140.dll' } | Select-Object -First 1
"found=" + $dll.FullName + " size=" + $dll.Length
$hdir='C:\Users\alt\.pi\agent\helpers\pi-computer-use'
Copy-Item $dll.FullName "$hdir\vcruntime140.dll" -Force
"applocal size=" + (Get-Item "$hdir\vcruntime140.dll").Length
$json='{"protocolVersion":4,"id":"a","cmd":"diagnostics","args":{}}'
$out = $json | & "$hdir\windows-bridge.exe" 2>&1 | Out-String
"RC=$LASTEXITCODE"
"RESP=" + $out.Substring(0,[Math]::Min(400,$out.Length))
