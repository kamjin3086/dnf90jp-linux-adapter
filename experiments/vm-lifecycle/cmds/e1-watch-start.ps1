start-process powershell -windowstyle hidden -argumentlist '-nop','-ep','bypass','-file',"$env:USERPROFILE\EXP\e1watch.ps1"
"watch started " + (Get-Date -Format s)
