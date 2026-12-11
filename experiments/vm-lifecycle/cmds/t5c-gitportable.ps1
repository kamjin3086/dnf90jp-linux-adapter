$ErrorActionPreference='Continue'
$dst="$env:LOCALAPPDATA\Programs\Git"
$g="$env:TEMP\GitPortable.exe"
if(-not (Test-Path "$dst\bin\bash.exe")){
  if(-not (Test-Path $g)){ Start-BitsTransfer -Source 'https://registry.npmmirror.com/-/binary/git-for-windows/v2.56.1.windows.2/PortableGit-2.56.1.2-64-bit.7z.exe' -Destination $g }
  "size=" + (Get-Item $g).Length
  start-process $g -wait -argumentlist "-y","-o$dst"
}
"bash=" + (Test-Path "$dst\bin\bash.exe")
$p=[Environment]::GetEnvironmentVariable('Path','User')
if($p -notlike "*$dst\cmd*"){ [Environment]::SetEnvironmentVariable('Path',"$dst\cmd;$dst\bin;$p",'User') }
& "$dst\cmd\git.exe" --version
