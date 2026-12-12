$A="C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog"
foreach($n in @("launcher.log","desktop-11620.log")){ curl.exe -s -T "$A\$n" "http://10.0.2.2:8080/put/g0-$n" | Out-Null }
"ok"
