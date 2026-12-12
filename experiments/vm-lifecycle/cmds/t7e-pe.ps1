$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
$b=[System.IO.File]::ReadAllBytes($h)
$peoff=[BitConverter]::ToInt32($b,0x3C); $machine=[BitConverter]::ToUInt16($b,$peoff+4)
"machine=0x{0:X4}" -f $machine
"deps check:"
foreach($d in 'vcruntime140.dll','vcruntime140_1.dll','uiautomationcore.dll','user32.dll'){
  "  $d = " + (Test-Path "C:\Windows\System32\$d")
}
# try again in default appdir with a fresh copy
$rc = start-process $h -ArgumentList 'diagnostics' -wait -PassThru -NoNewWindow
"again-exit=0x{0:X8}" -f $rc.ExitCode
