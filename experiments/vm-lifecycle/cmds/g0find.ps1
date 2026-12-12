Get-ChildItem "C:\Users\alt\EXP\AradServer" -Recurse -File -Include *.log -EA SilentlyContinue | Where-Object {$_.LastWriteTime -gt (Get-Date).AddMinutes(-15)} | Sort-Object LastWriteTime -Desc | Select-Object -First 10 | ForEach-Object { "$($_.LastWriteTime.ToString('HH:mm:ss'))|$($_.Length)|$($_.FullName)" }
"--- http2 markers:"
$hits=Get-ChildItem "C:\Users\alt\EXP\AradServer","C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog" -Recurse -Include *.log -EA SilentlyContinue | Select-String -Pattern "Framer RECV|Framer SENT|http2" -EA SilentlyContinue | Select-Object -First 6
$hits | ForEach-Object { $_.Filename + ": " + $_.Line.Substring(0,[Math]::Min(160,$_.Line.Length)) }
"--- sslkey:"
"sslkey=" + (Get-Item C:\sslkey.log -EA SilentlyContinue).Length
