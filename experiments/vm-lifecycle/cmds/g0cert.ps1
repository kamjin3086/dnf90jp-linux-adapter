$j=Get-Content "C:\Users\alt\EXP\AradServer\数据库\state\launcher\native-control.json" -Raw | ConvertFrom-Json
Add-Type -AssemblyName System.Security
$b=[Convert]::FromBase64String($j.credentials)
$p=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect($b,$null,'CurrentUser'))
($p | ConvertFrom-Json).certificate
