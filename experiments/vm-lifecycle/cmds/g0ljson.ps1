Get-ChildItem "C:\Users\alt\EXP\AradServer\数据库\state\launcher\local-config" -Recurse -Filter launcher.json | ForEach-Object { "## $($_.FullName)"; Get-Content $_.FullName -Raw }
