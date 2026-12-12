$filters=@"
1
0.0.0.0 0.0.0.0 0 0 6
"@
$filters | Out-File C:\Users\alt\pfilter.txt -Encoding ascii
pktmon filter remove 2>&1 | Out-Null
pktmon filter add -p 6 2>&1 | Out-Null
pktmon start --capture --comp nics --ring-buffer-size 500 -m real-time 2>&1
"capture started " + (Get-Date -Format s)
