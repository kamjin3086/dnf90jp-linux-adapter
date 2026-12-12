$c="C:\Users\alt\EXP\AradServer\数据库\state\launcher\mod-cache"
"size MB: " + [math]::Round(((Get-ChildItem $c -Recurse -File -EA SilentlyContinue | Measure-Object Length -Sum).Sum/1MB,1))
Get-ChildItem $c -Recurse -File -EA SilentlyContinue | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($c.Length+1) + "|" + $_.Length } | Out-File C:\Users\alt\g2mc-list.txt -Encoding UTF8
"files: " + (Get-ChildItem $c -Recurse -File -EA SilentlyContinue | Measure-Object).Count
