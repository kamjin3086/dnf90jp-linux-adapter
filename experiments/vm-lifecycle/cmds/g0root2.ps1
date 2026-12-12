Get-ChildItem "C:\Users\alt\EXP\AradServer" -Force | ForEach-Object { if($_.PSIsContainer){"DIR "+$_.Name}else{"{0,10} {1}" -f $_.Length,$_.Name} }
