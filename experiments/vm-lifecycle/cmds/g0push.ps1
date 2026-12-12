$src="C:\Users\alt\EXP\AradServer\启动器\MOD"
Get-ChildItem $src -Filter *.zip | ForEach-Object {
  $uri = "http://10.0.2.2:8080/put/mod_" + $_.Name
  try { $r = Invoke-WebRequest -Uri $uri -Method Put -InFile $_.FullName -UseBasicParsing -TimeoutSec 300; $_.Name + " " + $r.StatusCode } catch { $_.Exception.Message }
}
