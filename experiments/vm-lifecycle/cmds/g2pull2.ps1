$ErrorActionPreference="Continue"
$builds=@(
 "C:\Users\alt\EXP\AradServer\启动器\server\patchs\arad_client_starter\build",
 "C:\Users\alt\EXP\AradServer\启动器\server\patchs\arad_client_bridge\build",
 "C:\Users\alt\EXP\AradServer\启动器\server\patchs\arad_pvf_native\build")
New-Item C:\Users\alt\g2out -ItemType Directory -Force | Out-Null
foreach($b in $builds){
  Get-ChildItem $b -File | ForEach-Object { Copy-Item $_.FullName "C:\Users\alt\g2out\"; "$($_.Name) $($_.Length)" }
}
"--- manifest:"
$manifest = Get-ChildItem C:\Users\alt\g2out | ForEach-Object { "$($_.Name)|$($_.Length)|$($_.SHA256)" }
foreach($f in Get-ChildItem C:\Users\alt\g2out){ curl.exe -s -T $f.FullName "http://10.0.2.2:8080/put/g2-$($f.Name)" | Out-Null }
"uploaded $(Get-ChildItem C:\Users\alt\g2out | Measure-Object | % Count)"
