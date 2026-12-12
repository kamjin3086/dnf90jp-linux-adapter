$roots=@("C:\Users\alt\EXP\AradServer\数据库","C:\Users\alt\EXP\AradServer\启动器")
foreach($r in $roots){
  Get-ChildItem $r -Recurse -File -EA SilentlyContinue | Where {$_.Length -lt 5MB -and $_.Extension -notin '.exe','.dll','.pvf','.npk','.zip','.dat'} | ForEach-Object {
    try { $b=[IO.File]::ReadAllBytes($_.FullName); $s=[Text.Encoding]::ASCII.GetString($b); if($s.Contains("standalone login v1")){ "HIT: "+$_.FullName } } catch {}
  }
}
