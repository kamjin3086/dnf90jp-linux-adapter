for($try=0;$try -lt 5;$try++){
  $p=Get-Process ARAD,ARADServer,arad-launcher-gui,arad-control,arad-login,arad-game,arad_client_starter -EA SilentlyContinue
  if(-not $p){break}
  $p | ForEach-Object { try{ Stop-Process -Id $_.Id -Force -EA Stop }catch{} }
  Start-Sleep 3
}
$left=Get-Process ARAD,ARADServer,arad-launcher-gui,arad-control,arad-login,arad-game,arad_client_starter -EA SilentlyContinue
"left=" + (($left|ForEach-Object{$_.Name}) -join ',')
# now launch GUI with GODEBUG env so child arad-control (Go) dumps HTTP/2 frames to its stdout (launcher.log)
Remove-Item "C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\launcher.log" -EA SilentlyContinue
$env:GODEBUG="http2debug=1"
$env:SSLKEYLOGFILE="C:\Users\alt\sslkey.log"
Start-Process "C:\Users\alt\EXP\AradServer\启动器\ARADServer.exe" -WorkingDirectory "C:\Users\alt\EXP\AradServer\启动器" -RedirectStandardError "C:\Users\alt\godebug.log"
Start-Sleep 40
"control="+((Get-Process arad-control -EA SilentlyContinue).Id)+" gui="+((Get-Process ARADServer -EA SilentlyContinue).Id)
"godebug.log size="+(Get-Item C:\Users\alt\godebug.log -EA SilentlyContinue).Length
