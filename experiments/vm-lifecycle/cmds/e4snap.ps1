$ErrorActionPreference="Continue"
$e="$env:USERPROFILE\EXP"; $out="$env:TEMP\t4"
New-Item -ItemType Directory -Force -Path $out | Out-Null
Get-ChildItem "$e\AradServer" -Recurse -File -Force -EA SilentlyContinue | ForEach-Object {
  "{0}|{1}|{2}" -f $_.FullName.Substring($e.Length), $_.Length, $_.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
} | Sort-Object | Set-Content "$out\t4-launcher.txt" -Encoding UTF8
Compress-Archive -Path "$out\t4-launcher.txt" -DestinationPath "$env:TEMP\t4.zip" -Force
curl.exe -s -T "$env:TEMP\t4.zip" http://10.0.2.2:8080/put/t4.zip | Out-Null
& "$env:USERPROFILE\EXP\tools\sqlite3.exe" "file:C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3?mode=ro" "select 'chars='||(select count(*) from characters)||' items='||(select count(*) from character_items)||' q='||(select count(*) from character_active_quests)||' gold='||(select gold from characters);" | Out-File "$env:TEMP\t4db.txt" -Encoding UTF8
curl.exe -s -T "$env:TEMP\t4db.txt" http://10.0.2.2:8080/put/t4db.txt | Out-Null
"T4 snap done " + (Get-Date -Format s)
