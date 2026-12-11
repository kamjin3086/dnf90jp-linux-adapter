$ErrorActionPreference='Continue'; $ProgressPreference='SilentlyContinue'
$env:Path="C:\Users\alt\EXP\node;$env:Path"
npm config set registry https://registry.npmmirror.com 2>&1 | Out-Null
"--- npm i -g pi"
npm i -g @earendil-works/pi-coding-agent 2>&1 | Select-Object -Last 3
"pi-path=" + (Get-Command pi -EA SilentlyContinue).Source
"pi-ver=" + (pi --version 2>&1)
New-Item -ItemType Directory -Force "$env:USERPROFILE\.pi\agent" | Out-Null
curl.exe -s -o "$env:USERPROFILE\.pi\agent\models.json" http://10.0.2.2:8080/serve/pi/models.json
curl.exe -s -o "$env:USERPROFILE\.pi\agent\settings.json" http://10.0.2.2:8080/serve/pi/settings.json
"--- smoke"
$t = pi -p "Reply with exactly: PONG-MODEL-OK" 2>&1 | Out-String
"PI-SMOKE: " + $t.Trim()
