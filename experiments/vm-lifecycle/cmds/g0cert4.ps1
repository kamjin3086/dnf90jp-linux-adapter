$txt=Get-Content "C:\Users\alt\EXP\agent\vm-nc.json" -Raw
if($txt -match '"credentials":"([^"]+)"'){
  Add-Type -AssemblyName System.Security
  $b=[Convert]::FromBase64String($Matches[1])
  $p=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect($b,$null,'CurrentUser'))
  if($p -match '"certificate":"([^"]+)"'){ "CERTB64 " + $Matches[1] } else { "no cert in creds: " + $p.Substring(0,[Math]::Min(300,$p.Length)) }
}
