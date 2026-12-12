$d="$env:USERPROFILE\.pi\agent\npm\node_modules\@injaneity\pi-computer-use"
$env:Path="C:\Users\alt\EXP\node;$env:Path"
"pkg=" + (Test-Path $d)
Get-ChildItem $d -EA SilentlyContinue | Select-Object Name | Out-String
"--- manual setup-helper"
node "$d\scripts\setup-helper.mjs" 2>&1 | Out-String
"--- assets dir"
Get-ChildItem "$d\assets","$d\bin","$d\helper" -EA SilentlyContinue -Recurse | Select-Object FullName,Length | Out-String
