Get-ChildItem "C:\Users\alt\EXP\AradServer\启动器","C:\Users\alt\EXP\AradServer" -File -EA SilentlyContinue | Where {$_.Extension -in '.log','.txt' } | ForEach-Object { "$($_.FullName) ($($_.Length))" }
Get-ChildItem "C:\Users\alt\EXP\AradServer\启动器" -Recurse -Depth 2 -File -Include *.log -EA SilentlyContinue | ForEach-Object { "$($_.FullName) ($($_.Length))" }
