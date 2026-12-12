$g='C:\Users\alt\Desktop\Games\dnf-90jp'
"==== 使用说明 (launch instructions) ===="
Get-Content "$g\启动器\使用说明.txt" -Encoding UTF8 -EA SilentlyContinue
"==== EXP tree (fresh 1.7.6, never launched) ===="
Get-ChildItem "$env:USERPROFILE\EXP\AradServer" -Force -EA SilentlyContinue | Select Mode,Length,Name | Out-String
"==== version markers ===="
"Games arad-control sha=" + (Get-FileHash "$g\启动器\arad-control.exe").Hash.Substring(0,16)
$expCtrl = Get-ChildItem "$env:USERPROFILE\EXP\AradServer" -Recurse -Filter arad-control.exe -EA SilentlyContinue | Select -First 1
if($expCtrl){ "EXP arad-control sha=" + (Get-FileHash $expCtrl.FullName).Hash.Substring(0,16) + " size=" + $expCtrl.Length }
"manifest version fields:"
Select-String -Path "$g\启动器\manifest.json" -Pattern '"version"' -EA SilentlyContinue | Select -First 3
"==== launcher.log tail (last first-launch run) ===="
Get-Content "$g\启动器\ARAD\aradLog\launcher.log" -Tail 25 -EA SilentlyContinue
"==== 数据库 contents ===="
Get-ChildItem "$g\数据库" -Force -Recurse -EA SilentlyContinue | Select -First 25 FullName,Length | Out-String
