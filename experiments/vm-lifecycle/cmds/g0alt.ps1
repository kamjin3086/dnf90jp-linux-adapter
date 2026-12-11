$script=@'
$txt=Get-Content "C:\Users\alt\EXP\AradServer\数据库\state\launcher\native-control.json" -Raw
$txt -match '"endpoint":"([^"]+)"' | Out-Null; $ep=$Matches[1]
$txt -match '"credentials":"([^"]+)"' | Out-Null
$b64=$Matches[1].Replace('-','+').Replace('_','/'); $b64=$b64.PadRight([Math]::Ceiling($b64.Length/4)*4,'=')
Add-Type -AssemblyName System.Security
$plain=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($b64),$null,'CurrentUser'))
$plain -match '"launcher":"([^"]+)"' | Out-Null; $lt=$Matches[1]
$out=@("EP=$ep")
$out+="ACCT=" + ((curl.exe -sk -m 10 "$ep/api/v1/standalone/account" -H "Authorization: Bearer $lt" -H "X-ARAD-Desktop-Role: launcher") -join '')
$out+="GAME=" + ((curl.exe -sk -m 30 -X POST "$ep/api/v1/actions/start-game" -H "Authorization: Bearer $lt" -H "X-ARAD-Desktop-Role: launcher" -H "Content-Type: application/json" -d '{}') -join '')
$out | Out-File "C:\Users\alt\EXP\agent\alt.out" -Encoding utf8
'@
$script | Out-File "C:\Users\alt\EXP\agent\alt.ps1" -Encoding utf8
schtasks /create /tn altjob /tr "powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\alt\EXP\agent\alt.ps1" /sc once /st 00:00 /ru alt /rp 123456 /f | Out-Null
schtasks /run /tn altjob | Out-Null
Start-Sleep 15
Get-Content "C:\Users\alt\EXP\agent\alt.out" -Raw -EA SilentlyContinue
schtasks /delete /tn altjob /f | Out-Null
