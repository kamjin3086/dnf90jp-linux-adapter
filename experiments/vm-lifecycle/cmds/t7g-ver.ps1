$h='C:\Users\alt\.pi\agent\helpers\pi-computer-use\windows-bridge.exe'
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName=$h; $psi.RedirectStandardInput=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.UseShellExecute=$false
$p=[System.Diagnostics.Process]::Start($psi)
foreach($pv in 3,4,5){
  $p.StandardInput.WriteLine("{`"protocolVersion`":$pv,`"id`":`"a$pv`",`"cmd`":`"diagnostics`",`"args`":{}}")
  $p.StandardInput.Flush()
}
$sw=[Diagnostics.Stopwatch]::StartNew()
$lines=@()
while($sw.Elapsed.TotalSeconds -lt 6 -and $lines.Count -lt 3){
  $t=Task.WhenAny($p.StandardOutput.ReadLineAsync(),[Task]::Delay(1500)).Result
  if($t.IsCompleted -and $t.Result -ne $null){ $lines += $t.Result } else { break }
}
"RESPCOUNT=" + $lines.Count
$lines | ForEach-Object { "L: " + $_.Substring(0,[Math]::Min(200,$_.Length)) }
try{ $p.StandardInput.Close(); if(-not $p.WaitForExit(2000)){$p.Kill(); 'still-running-killed'} else { 'exit=0x{0:X8}' -f $p.ExitCode } }catch{}
