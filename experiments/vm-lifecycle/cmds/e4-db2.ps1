$sql="$env:USERPROFILE\EXP\tools\sqlite3.exe"
$db="file:C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3?mode=ro"
"counts: " + (& $sql $db "select 'chars='||(select count(*) from characters)||' items='||(select count(*) from character_items)||' fat='||(select count(*) from character_fatigue)||' quests='||(select count(*) from character_active_quests);")
"name/job/level/gold/pos:"
& $sql $db "select character_id,name,job,grow_type,level,exp,gold,town_id,area_id,pos_x,pos_y,tutorial_state,created_at from characters;"
"item sample:"
& $sql $db "select count(*),min(item_id) from character_items;" 2>&1
"wal:"; (Get-Item "C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3-wal").Length
