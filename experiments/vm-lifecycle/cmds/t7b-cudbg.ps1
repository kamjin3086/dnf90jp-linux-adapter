$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
$p=start-process $h -ArgumentList 'diagnostics' -wait -PassThru -RedirectStandardOutput $env:TEMP\cu.out -RedirectStandardError $env:TEMP\cu.err -NoNewWindow
'exit=' + $p.ExitCode
'OUT:'; Get-Content $env:TEMP\cu.out -Raw
'ERR:'; Get-Content $env:TEMP\cu.err -Raw
'help:'; (start-process $h -ArgumentList '--help' -wait -PassThru -RedirectStandardOutput $env:TEMP\cu2.out -NoNewWindow | Out-Null); Get-Content $env:TEMP\cu2.out -Raw
