"control=" + ((Get-Process arad-control -EA SilentlyContinue).Id) + " gui=" + ((Get-Process ARADServer -EA SilentlyContinue).Id)
"launcher.log size: " + (Get-Item "C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\launcher.log" -EA SilentlyContinue).Length
