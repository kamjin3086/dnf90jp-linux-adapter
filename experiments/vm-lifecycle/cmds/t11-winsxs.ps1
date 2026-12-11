$cands = Get-ChildItem "C:\Windows\WinSxS" -Directory -Filter "amd64_microsoft.vc*140*" -EA SilentlyContinue
$hits = foreach($c in $cands){ $f=Join-Path $c.FullName "vcruntime140.dll"; if(Test-Path $f){ Get-Item $f } }
$hits | ForEach-Object { $_.FullName + " size=" + $_.Length + " ver=" + $_.VersionInfo.FileVersion }
$best = $hits | Sort-Object Length -Descending | Select-Object -First 1
if($best){
  $hdir='C:\Users\alt\.pi\agent\helpers\pi-computer-use'
  Copy-Item $best.FullName "$hdir\vcruntime140.dll" -Force
  $j='{"protocolVersion":4,"id":"a","cmd":"diagnostics","args":{}}'
  $out = $j | & "$hdir\windows-bridge.exe" 2>&1 | Out-String
  "RC=$LASTEXITCODE"
  "RESP=" + $out.Substring(0,[Math]::Min(500,$out.Length))
} else { "NO WINSXS COPY" }
