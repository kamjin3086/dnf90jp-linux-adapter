$sql="$env:USERPROFILE\EXP\tools\sqlite3.exe"
$db="file:C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3?mode=ro"
"counts: " + (& $sql $db "select 'acc='||(select count(*) from accounts)||' chars='||(select count(*) from characters)||' items='||(select count(*) from character_items)||' fat='||(select count(*) from character_fatigue);")
"characters cols: " + (& $sql $db "select group_concat(name,',') from pragma_table_info('characters');" 2>&1)
$cols = (& $sql $db "select name from pragma_table_info('characters');" 2>$null)
$pick = ($cols | Where-Object { $_ -match 'name|level|class|job|created|exp' } | Select-Object -First 6) -join ','
if($pick){ "rows[$pick]:"; & $sql $db "select $pick from characters;" }
"--- still running pi worker cmd:"
Get-CimInstance Win32_Process -Filter "name='powershell.exe'" | ForEach-Object { $_.CommandLine } | Select-String 'piwork|e4' | Out-String
"--- windows now:"
tasklist | Select-String 'node.exe|ARAD' | Out-String
