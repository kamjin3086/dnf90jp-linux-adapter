Add-Type -AssemblyName System.Security
$p="C:\Users\alt\EXP\AradServer\数据库\state\launcher\native-control.json"
$enc=[IO.File]::ReadAllBytes($p)
"raw head: " + [BitConverter]::ToString($enc[0..7])
try {
  $dec=[System.Security.Cryptography.ProtectedData]::Unprotect($enc,$null,'CurrentUser')
  "decrypted " + $dec.Length
  [IO.File]::WriteAllBytes("$env:TEMP\nc-dec.json",$dec)
  Get-Content "$env:TEMP\nc-dec.json" -Raw -Encoding UTF8
} catch { "DPAPI CurrentUser failed: " + $_.Exception.Message }
