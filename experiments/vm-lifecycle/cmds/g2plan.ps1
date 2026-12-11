Get-ChildItem "C:\Users\alt\EXP\AradServer\数据库" -Recurse -Directory -EA SilentlyContinue | Where-Object {$_.Name -match "plan|mod-cache"} | Select-Object FullName
Get-ChildItem "C:\Users\alt\EXP\AradServer\数据库" -Recurse -File -Include *.plan.json,plan*.json -EA SilentlyContinue | Select FullName,Length | Format-Table -AutoSize | Out-String -Width 150
Get-ChildItem "C:\Users\alt\EXP\AradServer" -Recurse -File -Filter "*.json" -EA SilentlyContinue | Where-Object {$_.Name -match "plan"} | Select FullName,Length | Format-Table -AutoSize | Out-String -Width 150
