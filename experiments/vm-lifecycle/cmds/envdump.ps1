param([int]$Pid2)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class PR {
 [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] public static extern bool ReadProcessMemory(IntPtr h,IntPtr baseAddr,byte[] buf,int size,out IntPtr read);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
}
"@
$h=[PR]::OpenProcess(0x1010,$false,$Pid2)
if($h -eq [IntPtr]::Zero){ "OpenProcess failed"; exit }
function RD([IntPtr]$addr,[int]$len){ $b=New-Object byte[] $len; $r=[IntPtr]0; [void][PR]::ReadProcessMemory($h,$addr,$b,$len,[ref]$r); ,$b }
function U64([byte[]]$b,[int]$o){ [BitConverter]::ToUInt64($b,$o) }
$basic = RD ([IntPtr]0) 48
# PROCESS_BASIC_INFORMATION: x64 layout PebBaseAddress at offset 8
$bpeb=[BitConverter]::ToUInt64($basic,8)
"PEB64=$bpeb"
# PEB64+0x40 = Peb32Bit pointer for WoW64 processes
$p32buf = RD ([IntPtr]($bpeb+0x40)) 8
$peb32 = [BitConverter]::ToUInt32($p32buf,0)
"peb32=$peb32"
$ppBuf = RD ([IntPtr]$peb32) 16
$pp = [BitConverter]::ToUInt32($ppBuf,8)   # PEB32+0x08 ProcessParameters
$epBuf = RD ([IntPtr]$pp) 64
$envp = [BitConverter]::ToUInt32($epBuf,0x20)  # ProcessParameters+0x20 EnvironmentPointer
"envp=$envp"
$envLen = [BitConverter]::ToUInt32((RD ([IntPtr]($envp+4)) 8),4)
$buf = RD ([IntPtr]$envp) ($envLen+4)
$s=[Text.Encoding]::Unicode.GetString($buf,0,$envLen)
$s -split "`0" | Where-Object { $_ -match "^ARAD|^PATH=" } 
[void][PR]::CloseHandle($h)
