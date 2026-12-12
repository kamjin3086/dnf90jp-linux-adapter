Get-ChildItem "C:\Users\alt\EXP\AradServer\数据库" -Recurse -Depth 2 -EA SilentlyContinue | ForEach-Object {
  $rel=$_.FullName.Substring("C:\Users\alt\EXP\AradServer\数据库".Length+1)
  if($_.PSIsContainer){ $rel+"\" } else { $rel+" ("+$_.Length+")" }
} | Select -First 40
