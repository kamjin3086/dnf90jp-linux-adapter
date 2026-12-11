$w="$env:USERPROFILE\EXP\tools"; New-Item -ItemType Directory -Force $w | Out-Null
if(-not (Test-Path "$w\sqlite3.exe")){
  curl.exe -s -o "$w\st.zip" http://10.0.2.2:8080/serve/sqlite-tools.zip
  Expand-Archive "$w\st.zip" "$w" -Force
}
"sqlite3=" + (Test-Path "$w\sqlite3.exe")
$db="C:\Users\alt\EXP\AradServer\数据库\arad.sqlite3"
"tables:"
& "$w\sqlite3.exe" "file:$db`?mode=ro" ".tables" 2>&1
"game-ish tables sample:"
foreach($t in 'characters','character','account','users','roles'){
  $r = & "$w\sqlite3.exe" "file:$db`?mode=ro" "select count(*) from $t;" 2>&1
  if($r -notmatch 'Error|no such'){ "$t rows=$r" }
}
