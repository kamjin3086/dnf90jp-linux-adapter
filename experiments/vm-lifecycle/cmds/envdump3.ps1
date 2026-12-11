param([int]$ProcId)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class P3 {
 [DllImport("kernel32.dll",SetLastError=true)] public static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] public static extern bool ReadProcessMemory(IntPtr h,IntPtr baseAddr,byte[] buf,int size,out IntPtr read);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
 [DllImport("ntdll.dll")] public static extern int NtQueryInformationProcess(IntPtr h,int cls,IntPtr buf,int len,out int ret);
}
"@
function R4([IntPtr]$h,[long]$addr){ $b=New-Object byte[] 4; $r=[IntPtr]0; if(-not [P3]::ReadProcessMemory($h,[IntPtr]$addr,$b,4,[ref]$r)){return $null}; [BitConverter]::ToUInt32($b,0) }
$h=[P3]::OpenProcess(0x0410,$false,$ProcId)
if($h -eq [IntPtr]::Zero){ "open fail"; exit }
$buf=[Runtime.InteropServices.Marshal]::AllocHGlobal(48)
$ret=0
$st=[P3]::NtQueryInformationProcess($h,0,$buf,48,[ref]$ret)
$peb=[Runtime.InteropServices.Marshal]::ReadInt64($buf,8)
"st=$st peb=$($peb.ToString('x'))"
$peb32 = $peb -band 0xFFFFFFFF
$pp = R4 $h ($peb32 + 0x08)
"pp=$($pp.ToString('x'))"
$envp = R4 $h ($pp + 0x20)
$envn = R4 $h ($pp + 0x24)
"env=$($envp.ToString('x')) len=$envn"
$b=New-Object byte[] $envn
$r=[IntPtr]0
[void][P3]::ReadProcessMemory($h,[IntPtr]$envp,$b,$envn,[ref]$r)
$s=[Text.Encoding]::Unicode.GetString($b)
$s -split "`0" | Where-Object { $_ -match "^ARAD" }
[void][P3]::CloseHandle($h)
