$db="C:\Users\alt\EXP\AradServer\数据库\state\launcher\native-control.json"
Copy-Item $db "C:\Users\alt\EXP\agent\vm-nc.json" -Force
try { (Invoke-WebRequest -Uri "http://10.0.2.2:8080/put/vm-nc.json" -Method Put -InFile "C:\Users\alt\EXP\agent\vm-nc.json" -UseBasicParsing -TimeoutSec 60).StatusCode } catch { "ERR "+$_.Exception.Message }
