"==== port->proc map ===="
$map=@{}
foreach($pl in (netstat -ano | Select-String 'LISTENING')){
  $a=($pl -split '\s+') | Where-Object {$_}
  if($a -match '17680|17681|17683|7001|10010|10100|10111|10112|10120|10121'){ $map[$a[2]]=$a[3] }
}
foreach($k in $map.Keys){ $pr=Get-Process -Id $map[$k] -EA SilentlyContinue; "  $($k) pid=$($map[$k]) = $($pr.Path)" }
"==== game procs ===="
Get-Process ARAD,ARADServer,arad-control,arad-login,arad-game,arad_client_starter -EA SilentlyContinue | Select Name,Id,@{n='WS_MB';e={[int]($_.WorkingSet64/1MB)}},StartTime | Format-Table -Auto | Out-String
"==== client bridge files (injected) ===="
$cd='C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full'
Get-ChildItem $cd -Recurse -File -EA SilentlyContinue | Where-Object { $_.Name -match 'bridge|\.xem$|starter|arad-login|arad-game|arad-control' } | Select @{n='P';e={$_.FullName.Replace($cd,'')}},Length,LastWriteTime | Sort P | Out-String -Width 130
"==== control config.json (created this run) ===="
Get-Content "C:\Users\alt\EXP\AradServer\数据库\config.json" -EA SilentlyContinue
"==== bridge.log tail ===="
Get-Content "$cd\aradLog\client-1-bridge.log" -Tail 12 -EA SilentlyContinue
"==== launcher.log (this run) ===="
Get-Content 'C:\Users\alt\EXP\AradServer\启动器\ARAD\aradLog\launcher.log' -Tail 20 -EA SilentlyContinue
