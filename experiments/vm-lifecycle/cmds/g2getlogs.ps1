$d="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog"
foreach($n in @("client-5.log","client-5-bridge.log")){ curl.exe -s -T "$d\$n" "http://10.0.2.2:8080/put/vm-$n" | Out-Null }
"ok"
