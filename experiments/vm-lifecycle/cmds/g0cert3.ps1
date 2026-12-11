$txt=Get-Content "C:\Users\alt\EXP\agent\vm-nc.json" -Raw
if($txt -match '"certificate":"([^"]+)"') { "CERTB64 " + $Matches[1] } else { "not in json; decrypt needed"
  $j=$txt | ConvertFrom-Json
  Add-Type -AssemblyName System.Security
  $b=[Convert]::FromBase64String($j.credentials)
  $p=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect($b,$null,'CurrentUser'))
  if($p -match '"certificate":"([^"]+)"'){ "CERTB64 " + $Matches[1] } else { "still not found"; $p.Substring(0,200) }
}
