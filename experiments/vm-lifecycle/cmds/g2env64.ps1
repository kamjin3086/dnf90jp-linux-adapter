$ErrorActionPreference="Continue"
Add-Type @"
using System; using System.Runtime.InteropServices;
public class PE {
 [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] public static extern bool ReadProcessMemory(IntPtr h,IntPtr b,byte[] buf,int size,out IntPtr read);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
}
"@
function PeekM([IntPtr]$h,[long]$a,[int]$n){ $b=New-Object byte[] $n; $r=[IntPtr]0; [void][PE]::ReadProcessMemory($h,[IntPtr]$a,$b,$n,[ref]$r); ,$b }
$t=(Get-Process arad_client_starter -EA SilentlyContinue|Select -First 1)
if(-not $t){ "no starter"; exit }
"target starter pid=$($t.Id) base=$($t.BaseAddress)"
$h=[PE]::OpenProcess(0x410,$false,$t.Id)
$ba=$t.BaseAddress.ToInt64()
# PEB via NtQueryInformationProcess is complex; use Environment block from PEB at TEB->ProcessEnvironmentBlock
# For 32-bit on 64-bit host, easier: read via GetEnvironmentVariable from within? Not possible cross-proc.
# Use the ProcessParameters approach via PEB pointer embedded in PETHREAD; but easiest reliable: query PEB via NtQuery.
Add-Type 'using System;using System.Runtime.InteropServices;public class Q{[DllImport("ntdll.dll")]public static extern int NtQueryInformationProcess(IntPtr h,int c,byte[] b,int l,out int r);}'
$b0=New-Object byte[] 48
$ret=0
$st=[Q]::NtQueryInformationProcess($h,0,$b0,48,[ref]$ret)
$peb64=[BitConverter]::ToUInt32($b0,8)
"st=$st peb64=$($peb64.ToString('x'))"
$ppb=PeekM $h ($peb64+0x10) 4
$pp=[BitConverter]::ToUInt32($ppb,0)
"pp=$($pp.ToString('x'))"
$epb=PeekM $h ($pp+0x48) 4
$envp=[BitConverter]::ToUInt32($epb,0)
$enb=PeekM $h ($pp+0x4c) 4
$envn=[BitConverter]::ToUInt32($enb,0)
"envp=$($envp.ToString('x')) envn=$envn"
$eb=PeekM $h $envp $envn
$all=[Text.Encoding]::Unicode.GetString($eb) -split "`0"
$all | Where-Object { $_ -match "^ARAD" }
[void][PE]::CloseHandle($h)
