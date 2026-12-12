Get-ChildItem "C:\Users\alt\EXP\AradServer\启动器\MOD" -EA SilentlyContinue | Select Name,Length | Format-Table -Auto | Out-String -Width 120
