Get-ChildItem "C:\Users\alt\EXP\AradServer" | ForEach-Object { $_.Name + (($_.PSIsContainer) ? "\" : "") } | Select -First 12
"desktop dir:"; Get-ChildItem "C:\Users\alt\EXP\AradServer\启动器\desktop" -EA SilentlyContinue | Select -First 5 Name
