$env:GODEBUG="http2debug=1"
$env:SSLKEYLOGFILE="C:\Users\alt\sslkey.log"
Remove-Item "C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\launcher.log" -EA SilentlyContinue
Start-Process "C:\Users\alt\EXP\AradServer\arad-launcher-gui.exe" -WorkingDirectory "C:\Users\alt\EXP\AradServer"
Start-Sleep 45
"control="+((Get-Process arad-control -EA SilentlyContinue).Id)+" gui="+((Get-Process ARADServer -EA SilentlyContinue).Id)
"launcher.log="+(Get-Item "C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\launcher.log" -EA SilentlyContinue).Length
