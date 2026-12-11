$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
"ver=" + (Get-Item $h).Length + " " + (Get-AuthenticodeSignature $h -EA SilentlyContinue).Status
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $h; $psi.RedirectStandardInput=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.UseShellExecute=$false
$p=[System.Diagnostics.Process]::Start($psi)
$p.StandardInput.WriteLine('{"id":"1","command":"diagnostics"}')
Start-Sleep -Seconds 3
$stdoutTask=$p.StandardOutput.ReadToEndAsync(); $stderrTask=$p.StandardError.ReadToEndAsync()
$p.StandardInput.Close()
if(-not $p.WaitForExit(8000)){ "STILL RUNNING"; $p.Kill() } else { "exit=0x" + ('{0:X8}' -f $p.ExitCode) }
"OUT=" + $stdoutTask.Result
"ERR=" + $stderrTask.Result
