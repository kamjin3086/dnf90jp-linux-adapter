$ErrorActionPreference='Continue'; $ProgressPreference='SilentlyContinue'
"host=$(hostname) ts=$(Get-Date -Format s)"
foreach($u in 'https://registry.npmjs.org/-/ping','https://registry.npmmirror.com','https://nodejs.org/dist/index.json','http://10.0.2.2:8101/v1/models'){
  $c = curl.exe -s -o NUL -w "%{http_code}" -m 8 $u 2>$null
  "PROBE $u => $c"
}
$idx = curl.exe -s -m 20 https://nodejs.org/dist/index.json | ConvertFrom-Json
$rel = $idx | Where-Object { $_.lts } | Select-Object -First 1
"node-lts=$($rel.version)"
$msi = "C:\Users\alt\EXP\node.msi"
New-Item -ItemType Directory -Force C:\Users\alt\EXP | Out-Null
Start-BitsTransfer -Source "https://nodejs.org/dist/$($rel.version)/node-$($rel.version)-x64.msi" -Destination $msi -ErrorAction SilentlyContinue
if(-not (Test-Path $msi)){ curl.exe -sL -o $msi "https://nodejs.org/dist/$($rel.version)/node-$($rel.version)-x64.msi" }
"msi-size=" + (Get-Item $msi -ErrorAction SilentlyContinue).Length
start-process msiexec -wait -argumentlist "/i $msi /qn /norestart"
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
"node=" + (node -v) + " npm=" + (npm -v)
