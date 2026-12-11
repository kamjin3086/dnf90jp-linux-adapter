$src="C:\Users\alt\EXP\AradServer\启动器"
$items=@()
foreach($f in @("$src\..\arad_client_starter.exe","$src\server\patchs\arad_client_bridge\build\arad_client_bridge.dll","$src\server\patchs\arad_client_bridge\build\AradNativeWidescreen.dll","$src\server\patchs\arad_pvf_native\build\arad_pvf_native.dll")){ if(Test-Path $f){$items+=$f} }
"launcher root starter:"; Get-ChildItem "C:\Users\alt\EXP\AradServer" -Filter "*starter*" -Recurse -EA SilentlyContinue | Select-Object FullName,Length
"vc files near bridge:"; Get-ChildItem (Split-Path $items[0] -Parent) -EA SilentlyContinue | Where-Object {$_.Name -match "vcr|vcc|msvcp"} | Select Name,Length
New-Item C:\Users\alt\g2out -ItemType Directory -Force | Out-Null
foreach($f in $items){ Copy-Item $f "C:\Users\alt\g2out\" }
Get-ChildItem C:\Users\alt\g2out | Select Name,Length
