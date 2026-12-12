"E root:"; Get-ChildItem E:\ -Force | Select-Object Name,Length | Out-String
Get-ChildItem E:\ | ForEach-Object { if($_.PSIsContainer){ "DIR " + $_.Name + ": " + ((Get-ChildItem $_.FullName | Select-Object -First 5 Name) -join ' ') } }
$c = Get-ChildItem E:\ -Recurse -Filter ARAD.exe -EA SilentlyContinue | Select -First 2
$c | ForEach-Object { "ARAD: " + $_.FullName + " sha=" + (Get-FileHash $_.FullName).Hash.Substring(0,16) }
