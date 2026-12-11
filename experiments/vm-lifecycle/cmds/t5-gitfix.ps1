$ErrorActionPreference='Continue'; $ProgressPreference='SilentlyContinue'
$env:Path="C:\Users\alt\EXP\node;$env:Path"
"--- allow-scripts + reinstall computer-use"
npm config set allow-scripts=@injaneity/pi-computer-use --location=user 2>&1
pi remove npm:@injaneity/pi-computer-use 2>&1 | Select-Object -Last 1
pi install npm:@injaneity/pi-computer-use 2>&1 | Select-Object -Last 3
"--- git-for-windows (per-user)"
$g="$env:TEMP\Git-installer.exe"
$u='https://registry.npmmirror.com/-/binary/git-for-windows/v2.56.1.windows.2/Git-2.56.1.2-64-bit.exe'
"url=$u"
Start-BitsTransfer -Source $u -Destination $g
"installer=" + (Get-Item $g -EA SilentlyContinue).Length
start-process $g -wait -argumentlist '/VERYSILENT','/NORESTART','/CURRENTUSER','/NOCLOSEPROCESS'
$gb="$env:LOCALAPPDATA\Programs\Git\bin\bash.exe"
"gitbash=" + (Test-Path $gb) + " ver=" + (& "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe" --version 2>&1)
