$f="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog\launcher.log"
$pat='^\S+ \S+ \[[a-z]+\]\[[A-Z_]+\]'
Select-String -Path $f -Pattern $pat | ForEach-Object { if($_.Line -match $pat){$Matches[0]} } | Group-Object | Sort Count -Descending | Select -First 25 | ForEach-Object { "$($_.Count)`t$($_.Name)" }
