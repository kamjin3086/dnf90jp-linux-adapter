$base="C:\Users\alt\EXP\AradServer\数据库\state\launcher"
Get-ChildItem $base -Recurse -Depth 3 -EA SilentlyContinue | ForEach-Object {
  $rel=$_.FullName.Substring($base.Length+1)
  if($_.PSIsContainer){ $rel+"\" } else { $rel+" ("+$_.Length+")" }
} | Select -First 70
