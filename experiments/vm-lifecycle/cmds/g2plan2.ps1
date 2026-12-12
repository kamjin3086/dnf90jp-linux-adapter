foreach($d in "C:\Users\alt\EXP\AradServer\数据库\mod-config\state-3133078376\plans","C:\Users\alt\EXP\AradServer\数据库\state\launcher\mod-cache\plans"){
 "== $d"; Get-ChildItem $d -File -EA SilentlyContinue | Select Name,Length,LastWriteTime | Format-Table -AutoSize | Out-String -Width 140
}
"== mod-cache root:"; Get-ChildItem "C:\Users\alt\EXP\AradServer\数据库\state\launcher\mod-cache" -EA SilentlyContinue | Select Name,Length | Format-Table -AutoSize | Out-String -Width 100
New-Item C:\Users\alt\g2out2 -ItemType Directory -Force | Out-Null
Copy-Item "C:\Users\alt\EXP\AradServer\数据库\mod-config\state-3133078376\plans\*" C:\Users\alt\g2out2\ -EA SilentlyContinue
foreach($f in Get-ChildItem C:\Users\alt\g2out2){ curl.exe -s -T $f.FullName "http://10.0.2.2:8080/put/g2plan-$($f.Name)" | Out-Null }
"sent $(Get-ChildItem C:\Users\alt\g2out2 | Measure-Object | % Count)"
