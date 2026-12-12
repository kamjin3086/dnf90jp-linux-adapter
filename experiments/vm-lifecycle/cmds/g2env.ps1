$d="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog"
Get-ChildItem $d -File | Sort LastWriteTime -Desc | Select -First 8 Name,Length,LastWriteTime | Format-Table -AutoSize | Out-String -Width 120
$f=(Get-ChildItem $d -Filter "starter*.log" -EA SilentlyContinue | Sort LastWriteTime -Desc | Select -First 1)
if($f){ "== $($f.Name)"; Get-Content $f.FullName -TotalCount 40 }
$any=(Get-ChildItem $d -File | Where-Object {$_.Name -match "starter|client-1"} | Sort LastWriteTime -Desc | Select -First 2)
foreach($x in $any){ "== $($x.Name)"; Select-String -Path $x.FullName -Pattern "ARAD_|MOD_PLAN|RUNTIME_MOD|CLIENT_DLLS|env" -EA SilentlyContinue | Select -First 12 | ForEach-Object {$_.Line} }
