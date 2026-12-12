$hits = Get-ChildItem "C:\Windows\WinSxS" -Recurse -Filter "vcruntime140.dll" -EA SilentlyContinue | Where-Object Length -gt 50000
$hits | ForEach-Object { $_.FullName + " " + $_.Length + " " + $_.VersionInfo.FileVersion } | Select-Object -First 5
$best = $hits | Sort-Object { $_.VersionInfo.FileVersion } -Descending | Select-Object -First 1
if($best){
  $hdir='C:\Users\alt\.pi\agent\helpers\pi-computer-use'
  Copy-Item $best.FullName "$hdir\vcruntime140.dll" -Force
  $out = '{"protocolVersion":4,"id":"a","cmd":"diagnostics","args":{}}' | & "$hdir\windows-bridge.exe" 2>&1 | Out-String
  "RC=$LASTEXITCODE RESP=" + $out.Substring(0,[Math]::Min(500,$out.Length))
} else { "NONE" }
