$f="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog\launcher.log"
$t="C:\Users\alt\EXP\agent\launcher-copy.log"
Copy-Item $f $t -Force
try { $r=Invoke-WebRequest -Uri "http://10.0.2.2:8080/put/vm-launcher.log" -Method Put -InFile $t -UseBasicParsing -TimeoutSec 120; "PUT "+$r.StatusCode } catch { "ERR "+$_.Exception.Message }
