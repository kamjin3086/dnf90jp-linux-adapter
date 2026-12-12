$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName=$h; $psi.RedirectStandardInput=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.UseShellExecute=$false
$p=[System.Diagnostics.Process]::Start($psi)
$p.StandardInput.WriteLine('{"protocolVersion":4,"id":"a","cmd":"diagnostics","args":{}}')
$p.StandardInput.Flush()
Start-Sleep 2
$got=$p.StandardOutput.ReadLine()
"RESP=" + $got
try{ $p.StandardInput.Close(); if(-not $p.WaitForExit(3000)){$p.Kill()} }catch{}
