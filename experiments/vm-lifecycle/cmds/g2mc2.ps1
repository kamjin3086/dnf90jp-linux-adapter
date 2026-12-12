$c="C:\Users\alt\EXP\AradServer\数据库\state\launcher\mod-cache"
Get-ChildItem $c -Recurse -File -EA SilentlyContinue | Sort-Object FullName | ForEach-Object { $_.FullName.Substring($c.Length+1) + "|" + $_.Length }
Compress-Archive -Path "$c\*" -DestinationPath C:\Users\alt\g2mc.zip -Force
curl.exe -s -T C:\Users\alt\g2mc.zip http://10.0.2.2:8080/put/g2mc.zip | Out-Null
"zip sent " + (Get-Item C:\Users\alt\g2mc.zip).Length
