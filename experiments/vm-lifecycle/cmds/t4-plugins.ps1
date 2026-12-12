$ErrorActionPreference='Continue'; $ProgressPreference='SilentlyContinue'
$env:Path="C:\Users\alt\EXP\node;$env:Path"
foreach($p in 'npm:pi-web-access','npm:pi-subagents','npm:pi-agent-browser-native','npm:@injaneity/pi-computer-use'){
  "--- install $p"
  pi install $p 2>&1 | Select-Object -Last 4
}
"--- settings after"
Get-Content "$env:USERPROFILE\.pi\agent\settings.json" -Raw
"--- tools smoke"
pi -p "List every tool name you can call, one per line, nothing else." 2>&1 | Out-String
