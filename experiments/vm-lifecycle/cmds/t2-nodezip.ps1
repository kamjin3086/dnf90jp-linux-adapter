$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'
$dir='C:\Users\alt\EXP\node'
$env:Path = "C:\Windows\System32\curl.exe;$env:Path"
$v='v26.15.0'
if(-not (Test-Path "$dir\node.exe")){
  if(-not (Test-Path 'C:\Users\alt\EXP\node.zip')){
    Start-BitsTransfer -Source "https://nodejs.org/dist/$v/node-$v-win-x64.zip" -Destination 'C:\Users\alt\EXP\node.zip'
  }
  "zip=" + (Get-Item 'C:\Users\alt\EXP\node.zip').Length
  Expand-Archive 'C:\Users\alt\EXP\node.zip' 'C:\Users\alt\EXP\nx' -Force
  New-Item -ItemType Directory -Force $dir | Out-Null
  Copy-Item "C:\Users\alt\EXP\nx\node-$v-win-x64\*" $dir -Recurse -Force
  $p=[Environment]::GetEnvironmentVariable('Path','User')
  if($p -notlike "*$dir*"){ [Environment]::SetEnvironmentVariable('Path',"$dir;$p",'User') }
}
$env:Path="$dir;$env:Path"
"node=" + (node -v)
"npm=" + (npm -v)
