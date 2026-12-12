$g='C:\Users\alt\Desktop\Games\dnf-90jp'
"==== 使用说明 ===="
Get-Content "$g\使用说明.txt" -Encoding UTF8 -EA SilentlyContinue | Select-Object -First 60
"==== drives ===="
Get-PSDrive -PSProvider FileSystem | Select Name,Root,Used | Out-String
"==== D client ===="
if(Test-Path 'D:\DNF_JP_90_Full'){
  (Get-ChildItem 'D:\DNF_JP_90_Full' | Select -First 12 Name | Out-String)
  "ARAD.exe sha=" + (Get-FileHash 'D:\DNF_JP_90_Full\ARAD.exe' -EA SilentlyContinue).Hash
} else { "no D:\DNF_JP_90_Full"; Get-ChildItem D:\ -EA SilentlyContinue | Select Name | Out-String }
"==== game tree top ===="
Get-ChildItem $g -Force | Select Mode,Length,Name | Out-String
"launcher dir:"; Get-ChildItem "$g\启动器" -EA SilentlyContinue | Select Length,Name | Out-String
"==== existing state ===="
foreach($p in "$g\数据库","$g\state","$g\logs","$env:LOCALAPPDATA\dnf-90jp","$env:APPDATA\dnf-90jp","$env:LOCALAPPDATA\AradServer","$env:USERPROFILE\EXP\AradServer"){
  "$p = " + (Test-Path $p) }
"==== procs ===="
(Get-Process | Where-Object { $_.Name -match 'arad|ARAD|Go' } | Out-String)
"==== logs from earlier run ===="
Get-ChildItem "$g\启动器" -Recurse -Include *.log,*.db,*.sqlite* -EA SilentlyContinue | Select LastWriteTime,Length,FullName | Out-String
