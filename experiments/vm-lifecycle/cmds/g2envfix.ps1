$code=@'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class ER6 {
 [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h,IntPtr b,byte[] o,int s,out IntPtr r);
 [StructLayout(LayoutKind.Sequential)] struct PBI { public IntPtr a; public IntPtr Peb; public IntPtr c; public IntPtr d; public IntPtr e; public IntPtr f; }
 [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h,int c,ref PBI o,int l,out int r);
 static byte[] Read(IntPtr h,long a,int n){ var b=new byte[n]; IntPtr r; ReadProcessMemory(h,(IntPtr)a,b,n,out r); return b; }
 public static string Dump(int pid){
   var h=OpenProcess(0x410,false,pid);
   var pbi=new PBI(); int ret; NtQueryInformationProcess(h,0,ref pbi,Marshal.SizeOf(pbi),out ret);
   long peb=pbi.Peb.ToInt64();
   long pp=BitConverter.ToInt64(Read(h,peb+0x20,8),0);
   long env=BitConverter.ToInt64(Read(h,pp+0x80,8),0);
   long esize=BitConverter.ToInt64(Read(h,pp+0x88,8),0);
   var sb=new StringBuilder(); sb.AppendLine("env=0x"+env.ToString("x")+" sizefield="+esize);
   if(env==0) return sb+"no-env";
   var s=Encoding.Unicode.GetString(Read(h,env,98304));
   int e2=s.IndexOf("\0\0",StringComparison.Ordinal); if(e2>0) s=s.Substring(0,e2);
   foreach(var e in s.Split('\0')) if(e.Length>0) sb.AppendLine("E|"+e);
   return sb.ToString();
 }
}
'@
Add-Type -TypeDefinition $code
$p=(Get-Process ARAD -EA SilentlyContinue|Select -First 1).Id
if(-not $p){"no client";exit}
"client=$p"
[ER6]::Dump($p)
