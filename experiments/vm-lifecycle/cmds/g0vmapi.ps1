$ErrorActionPreference="SilentlyContinue"
$nc="C:\Users\alt\EXP\AradServer\数据库\state\launcher\native-control.json"
$j=Get-Content $nc -Raw | ConvertFrom-Json
$ep=$j.endpoint
$b64=[Convert]::FromBase64String($j.credentials)
Add-Type -AssemblyName System.Security
$plain=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect($b64,$null,'CurrentUser'))
$tok=($plain | ConvertFrom-Json).launcher
$cur=[Security.Cryptography.X509Certificates.X509Certificate2Collection]::new()
function C($m,$p,$body){
  $args=@("-sk","-m","15","$ep$p","-H","Authorization: Bearer $tok","-H","X-ARAD-Desktop-Role: launcher")
  if($m -ne "GET"){ $args+=@("-X",$m,"-H","Content-Type: application/json") ; if($body){$args+=@("-d",$body)} }
  (Invoke-Expression "curl.exe $($args -join ' ')") -join ''
}
"EP=$ep"
"## standalone/account:"; C "GET" "/api/v1/standalone/account"
"## session:"; (C "GET" "/api/v1/session") -replace ',"capabilities.*','' 
