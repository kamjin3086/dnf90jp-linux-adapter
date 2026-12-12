$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
Unblock-File $h
"zone=$(Get-Content $h -Stream Zone.Identifier -EA SilentlyContinue)"
$json='{"protocolVersion":4,"id":"a","cmd":"diagnostics","args":{}}'
$out = ('{' + "`"protocolVersion`":4,`"id`":`"a`",`"cmd`":`"diagnostics`",`"args`":{}}") | & $h 2>&1 | Out-String
"RC=$LASTEXITCODE OUT=" + $out
