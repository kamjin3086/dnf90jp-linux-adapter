$g='C:\Users\alt\Desktop\Games\dnf-90jp'
$e="$env:USERPROFILE\EXP\AradServer"
"==== EXP fresh tree (E1 launcher root) ===="
Get-ChildItem $e -Recurse -Depth 1 -Force | Select-Object @{n='P';e={$_.FullName.Replace($e,'')}},Length | Out-String -Width 110
"==== EXP 数据库 state (must be empty) ===="
Get-ChildItem "$e\数据库" -Recurse -Force -EA SilentlyContinue | Select FullName,Length | Out-String
"==== GUI entry exe ===="
foreach($p in "$e\启动器\desktop\ARADServer.exe","$e\启动游戏.lnk","$e\启动器\ARADServer.exe"){ "$p = " + (Test-Path $p) }
"==== client dir bridge files (already injected from 12/10) ===="
Get-ChildItem "$g\DNF_JP_90_Full" -File -EA SilentlyContinue | Where-Object { $_.Name -match 'arad|ARAD|starter|bridge' } | Select Name,Length,LastWriteTime | Out-String
