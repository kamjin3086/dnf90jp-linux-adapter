$f="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog\launcher.log"
"size=" + (Get-Item $f).Length
Select-String -Path $f -Pattern "identity|bind|account|standalone|desktop|window|client-start|CLIENT" -SimpleMatch:$false | Select-Object -Last 40 | ForEach-Object { $_.Line.Substring(0,[Math]::Min(220,$_.Line.Length)) }
