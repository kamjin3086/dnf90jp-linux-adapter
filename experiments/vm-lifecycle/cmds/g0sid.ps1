$b="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full"
Get-ChildItem $b -File | Where {$_.Length -lt 8000} | ForEach-Object { "$($_.Name) ($($_.Length))" } | Select -First 40
"--- files mentioning server- hash anywhere small:"
foreach($f in Get-ChildItem $b -File -EA SilentlyContinue | Where {$_.Length -lt 3000 -and $_.Extension -in '.dat','.ini','.json','.txt','.cfg','.xml'}) {
  $c = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($f.FullName))
  if($c -match '[0-9a-f]{64}') { "HIT $($f.Name): " + (($c | Select -Pattern '[0-9a-f]{64}' -AllMatches).Matches[0].Value) }
}
