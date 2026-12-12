# e1watch.ps1 - detached E1 process/port/window logger; stops on stop-file or 50 min
$stop="$env:USERPROFILE\EXP\watch.stop"; $logf="$env:USERPROFILE\EXP\e1-watch.log"
Remove-Item $stop -EA SilentlyContinue
if(-not ('WE' -as [type])){
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public class WE {
  delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EP c, IntPtr l);
  [DllImport("user32.dll")] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  public static string Titles() {
    var sb = new StringBuilder();
    EnumWindows((h,l) => { if (IsWindowVisible(h)) { var t = new StringBuilder(256); GetWindowTextW(h,t,256); var s = t.ToString(); if (s.Length > 0) sb.Append(s).Append(" ;; "); } return true; }, IntPtr.Zero);
    return sb.ToString();
  }
}
'@
}
$t0=(Get-Date)
while((Get-Date)-lt $t0.AddMinutes(50)){
  if(Test-Path $stop){ break }
  $ts=Get-Date -Format 'HH:mm:ss'
  $pr=(Get-Process | Where-Object { $_.Name -match 'arad|ARAD' } | ForEach-Object { "$($_.Name):$($_.Id)" }) -join ' '
  $net=(netstat -ano | Select-String 'LISTENING' | Select-String '17680|7001|17681|8100|8443|2701[0-9]' | ForEach-Object { ($_ -split '\s+')[1..2] -join '>' }) -join ' '
  $win=[WE]::Titles()
  "$ts | P: $pr | NET: $net | W: $win" | Out-File -Append -Encoding utf8 $logf
  Start-Sleep -Seconds 3
}
Copy-Item $logf "$env:TEMP\e1-watch.log" -Force
curl.exe -s -T "$env:TEMP\e1-watch.log" http://10.0.2.2:8080/put/e1-watch.log | Out-Null
