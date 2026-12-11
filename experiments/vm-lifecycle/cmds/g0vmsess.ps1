$txt=Get-Content "C:\Users\alt\EXP\AradServer\数据库\state\launcher\native-control.json" -Raw
$txt -match '"endpoint":"([^"]+)"' | Out-Null; $ep=$Matches[1]
$txt -match '"credentials":"([^"]+)"' | Out-Null
$b64=$Matches[1].Replace('-','+').Replace('_','/'); $b64=$b64.PadRight([Math]::Ceiling($b64.Length/4)*4,'=')
Add-Type -AssemblyName System.Security
$plain=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($b64),$null,'CurrentUser'))
$plain -match '"launcher":"([^"]+)"' | Out-Null; $lt=$Matches[1]
"EP=$ep"
(curl.exe -sk -m 10 "$ep/api/v1/standalone/account" -H "Authorization: Bearer $lt" -H "X-ARAD-Desktop-Role: launcher") -join ''
