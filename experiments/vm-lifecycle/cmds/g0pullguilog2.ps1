$src="C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\desktop-6368.log"
"src exists: " + (Test-Path $src)
Copy-Item -LiteralPath $src -Destination "C:\Users\alt\EXP\agent\guilog.log" -Force
try { (Invoke-WebRequest -Uri "http://10.0.2.2:8080/put/guilog.log" -Method Put -InFile "C:\Users\alt\EXP\agent\guilog.log" -UseBasicParsing -TimeoutSec 60).StatusCode } catch { "ERR "+$_.Exception.Message }
