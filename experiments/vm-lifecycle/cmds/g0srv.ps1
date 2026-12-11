$base="C:\Users\alt\EXP\AradServer\启动器\server"
Get-ChildItem $base -Depth 1 -EA SilentlyContinue | ForEach-Object {
  $rel=$_.FullName.Substring($base.Length+1)
  if($_.PSIsContainer){ $rel+"\" } else { $rel+" ("+$_.Length+")" }
} | Select -First 25
