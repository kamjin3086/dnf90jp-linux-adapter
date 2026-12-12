$f="C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full\aradLog\launcher.log"
Select-String -Path $f -Pattern "identity","standalone","account","attached" | ForEach-Object { $i=$_.Line.IndexOf("2026"); if($i -lt 0){$i=0}; $s=$_.Line.Substring($i); if($s.Length -gt 150){$s=$s.Substring(0,150)}; [Console]::OutputEncoding=[Text.Encoding]::UTF8; $s } | Select-Object -Last 30
