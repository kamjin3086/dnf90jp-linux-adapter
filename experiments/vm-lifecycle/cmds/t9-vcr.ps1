foreach($p in 'C:\Windows\System32\vcruntime140.dll','C:\Windows\SysWOW64\vcruntime140.dll'){
  if(Test-Path $p){ $b=[IO.File]::ReadAllBytes($p); $pe=[BitConverter]::ToInt32($b,0x3C)
    "$p mach=0x$('{0:X4}' -f [BitConverter]::ToUInt16($b,$pe+4)) size=$($b.Length)" }
  else { "$p MISSING" }
}
foreach($p in 'C:\Windows\System32\vcruntime140_1.dll','C:\Windows\System32\msvcp140.dll'){
  if(Test-Path $p){ $b=[IO.File]::ReadAllBytes($p); $pe=[BitConverter]::ToInt32($b,0x3C)
    "$p mach=0x$('{0:X4}' -f [BitConverter]::ToUInt16($b,$pe+4)) size=$($b.Length)" } else { "$p MISSING" } }
"OS arch: $env:PROCESSOR_ARCHITECTURE"
