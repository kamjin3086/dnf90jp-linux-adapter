$sql="$env:USERPROFILE\EXP\tools\sqlite3.exe"
$db="file:C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3?mode=ro"
"--- runtime_configurations schema:"
& $sql $db "select group_concat(name,',') from pragma_table_info('runtime_configurations');"
"--- runtime_configurations dump:"
& $sql $db ".mode line" "select * from runtime_configurations;" 2>&1 | Select-Object -First 60
"--- Mods settings.json:"
$p="C:\Users\alt\EXP\AradServer\数据库\Mods\settings.json"
if(Test-Path $p){ Get-Content $p -Raw -Encoding UTF8 } else { "MISSING" }
"--- mods table?"
& $sql $db "select name from sqlite_master where type='table' and (name like '%mod%' or name like '%config%' or name like '%setting%' or name like '%consent%' or name like '%startup%');"
