$txt=Get-Content "C:\Users\alt\EXP\agent\vm-nc.json" -Raw
$txt -match '"credentials":"([^"]+)"' | Out-Null
$b64=$Matches[1].Replace('-','+').Replace('_','/')
$b64=$b64.PadRight([Math]::Ceiling($b64.Length/4)*4,'=')
Add-Type -AssemblyName System.Security
$b=[Convert]::FromBase64String($b64)
$p=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect($b,$null,'CurrentUser'))
if($p -match '"certificate":"([^"]+)"'){ "CERTB64 " + $Matches[1] } else { "nosecret: "+$p.Substring(0,[Math]::Min(200,$p.Length)) }
