# e1snap.ps1 <tag> - snapshot E1 roots and PUT zip back
param([Parameter(Mandatory=$true)][string]$Tag)
$ErrorActionPreference='Continue'
$E1="$env:USERPROFILE\EXP\snaps\$Tag"; New-Item -ItemType Directory -Force $E1 | Out-Null
function FileTree($root,$out,$hashLimit){
  if(-not (Test-Path $root)){ "MISSING $root" | Out-File $out; return }
  Get-ChildItem -Recurse -Force -File $root -ErrorAction SilentlyContinue | ForEach-Object {
    $h=''
    if($_.Length -le $hashLimit){ try{ $h=(Get-FileHash -Algorithm SHA256 $_.FullName -ErrorAction Stop).Hash }catch{} }
    '{0}|{1}|{2:o}|{3}' -f $_.FullName,$_.Length,$_.LastWriteTime,$h
  } | Sort-Object | Out-File -Encoding utf8 $out
}
$G="C:\Users\alt\EXP\AradServer"
$C="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full"
FileTree $G "$E1\tree-launcher.csv" 200MB
FileTree $C "$E1\tree-client.csv" 5MB
FileTree "$env:LOCALAPPDATA" "$E1\tree-localappdata.csv" 0
FileTree "$env:APPDATA" "$E1\tree-appdata.csv" 0
FileTree "$env:TEMP" "$E1\tree-temp.csv" 0
reg.exe query "HKCU\Software" /s > "$E1\reg-hkcu.txt" 2>&1
reg.exe query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" /s > "$E1\reg-hklm-run.txt" 2>&1
Get-Process | Select Name,Id,Path,StartTime | Sort Name | Out-File -Encoding utf8 "$E1\procs.txt"
netstat -ano | Out-File -Encoding utf8 "$E1\netstat.txt"
try{ Add-Type -TypeDefinition 'using System;using System.Text;using System.Runtime.InteropServices;public class WE{[DllImport("user32.dll")]static extern bool EnumWindows(EnumProc c,IntPtr l){return true;}public static string Empty(){return "";}}' -EA SilentlyContinue }catch{}
Get-Date -Format o | Out-File "$E1\time.txt"
Compress-Archive -Path $E1 -DestinationPath "$env:USERPROFILE\EXP\snaps\$Tag.zip" -Force
curl.exe -s -T "$env:USERPROFILE\EXP\snaps\$Tag.zip" "http://10.0.2.2:8080/put/$Tag.zip"
"DONE $Tag"
