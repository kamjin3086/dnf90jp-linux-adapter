param([int]$ProcId)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class PRM {
 [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] public static extern bool ReadProcessMemory(IntPtr h,IntPtr baseAddr,byte[] buf,int size,out IntPtr read);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
 [DllImport("ntdll.dll")] public static extern int NtQueryInformationProcess(IntPtr h,int cls,IntPtr buf,int len,out int ret);
}
"@
$h=[PRM]::OpenProcess(0x0410,$false,$ProcId)
if($h -eq [IntPtr]::Zero){ "OpenProcess failed " + [Runtime.InteropServices::Marshal]::GetLastWin32Error(); exit }
$buf=[Runtime.InteropServices.Marshal]::AllocHGlobal(48)
$ret=0
$st=[PRM]::NtQueryInformationProcess($h,0,$buf,48,[ref]$ret)
"status=$st"
$bpeb=[Runtime.InteropServices.Marshal]::Int64ToPtr([Runtime.InteropServices.Marshal]::ReadInt64($buf,8))
"peb=$($bpeb.ToInt64().ToString('x'))"
$pebRead=[PRM]::ReadProcessMemory
$read=[IntPtr]0
$b32=New-Object byte[] 8
# For WoW64 (32-bit target): 64-bit PEB + 0x40 -> the 32-bit PEB pointer value at that location?
$peb32buf=New-Object byte[] 8
[void]([PRM]::ReadProcessMemory($h,[IntPtr]($bpeb.ToInt64()+0x08),$peb32buf,8,[ref]$read))
$pp32=[BitConverter]::ToUInt64($peb32buf,0)
"procParams=$($pp32.ToString('x'))"
$ppb=New-Object byte[] 64
[void]([PRM]::ReadProcessMemory($h,[IntPtr]$pp32,$ppb,64,[ref]$read))
$envp=[BitConverter]::ToUInt64($ppb,0x20)
"envptr=$($envp.ToString('x'))"
$szb=New-Object byte[] 8
[void]([PRM]::ReadProcessMemory($h,[IntPtr]($envp+4),$szb,8,[ref]$read))
$envlen=[BitConverter]::ToUInt32($szb,4)
"envlen=$envlen"
$eb=New-Object byte[] ($envlen)
[void]([PRM]::ReadProcessMemory($h,[IntPtr]$envp,$eb,$envlen,[ref]$read))
$s=[Text.Encoding]::Unicode.GetString($eb)
$s -split "`0" | Where-Object { $_ -match "^ARAD" }
[void][PRM]::CloseHandle($h)
