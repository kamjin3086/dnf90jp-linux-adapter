$b="C:\Users\alt\EXP\AradServer\数据库"
Get-ChildItem "$b\state","$b\desktop","$b\mod-config","$b\AiParty" -Recurse -Depth 3 -EA SilentlyContinue | ForEach-Object {
  $rel=$_.FullName.Substring($b.Length+1)
  if($_.PSIsContainer){ $rel+"\" } else { $rel+" ("+$_.Length+")" }
}
"--- session-ish file contents:"
foreach($f in Get-ChildItem "$b\desktop","$b\state" -Recurse -EA SilentlyContinue | Where{!$_.PSIsContainer -and $_.Length -lt 4000}) { "## $($f.FullName.Substring($b.Length+1))"; Get-Content $f.FullName -Raw -EA SilentlyContinue | Select -First 1 }
