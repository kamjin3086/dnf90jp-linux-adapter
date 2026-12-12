$db="C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3"
$dst="C:\Users\alt\EXP\agent\vm-arad.sqlite3"
Copy-Item $db $dst -Force
$uri="http://10.0.2.2:8080/put/vm-arad.sqlite3"
try { $r=Invoke-WebRequest -Uri $uri -Method Put -InFile $dst -UseBasicParsing -TimeoutSec 300; "PUT "+$r.StatusCode } catch { "ERR: "+$_.Exception.Message }
