$env:Path="$env:LOCALAPPDATA\Programs\Git\cmd;$env:LOCALAPPDATA\Programs\Git\bin;C:\Users\alt\EXP\node;$env:Path"
Set-Location C:\Users\alt
$out = pi -p "Do exactly two things: (1) with the bash tool run: uname -a (2) with the computer-use tools, list the top-level windows currently on this desktop (find_roots is enough). Then reply in exactly this format:`nBASH: <uname output>`nWINDOWS: <one line, window titles separated by ;>" 2>&1 | Out-String
"==== PI RESULT ===="
$out
