$g="$env:TEMP\Git-installer.exe"
"exists=" + (Test-Path $g) + " size=" + (Get-Item $g -EA SilentlyContinue).Length
$p = start-process $g -wait -PassThru -argumentlist '/VERYSILENT','/CURRENTUSER','/NORESTART','/SUPPRESSMSGBOXES','/LOG=C:\Users\alt\gitinst.log'
"exit=" + $p.ExitCode
if(Test-Path C:\Users\alt\gitinst.log){ Get-Content C:\Users\alt\gitinst.log | Select-Object -Last 8 }
"bash=" + (Test-Path "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe")
