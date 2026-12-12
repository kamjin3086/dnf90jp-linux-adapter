 $ProcId=(Get-Process ARAD -EA SilentlyContinue|Select -First 1).Id
if(-not $ProcId){'no client';exit}
$code = @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class EnvReader {
 [StructLayout(LayoutKind.Sequential)] struct PBI { public IntPtr a; public IntPtr Peb; public IntPtr c; public IntPtr d; public IntPtr e; public IntPtr f; }
 [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h,IntPtr b,byte[] o,int s,out IntPtr r);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll")] static extern bool IsWow64Process(IntPtr h,out bool w);
 [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h,int c,ref PBI o,int l,out int r);
 static byte[] Read(IntPtr h,long a,int n){ var b=new byte[n]; IntPtr r; ReadProcessMemory(h,(IntPtr)a,b,n,out r); return b; }
 public static string Dump(int pid){
   var h=OpenProcess(0x410,false,pid); if(h==IntPtr.Zero) return "openfail:"+Marshal.GetLastWin32Error();
   bool wow; IsWow64Process(h,out wow);
   var pbi=new PBI(); int ret; var st=NtQueryInformationProcess(h,0,ref pbi,Marshal.SizeOf(pbi),out ret);
   long peb=pbi.Peb.ToInt64();
   long pp, envp; int envn;
   if(!wow){
     pp=BitConverter.ToInt64(Read(h,peb+0x20,8),0);
     envp=BitConverter.ToInt64(Read(h,pp+0x88,8),0);
     envn=BitConverter.ToInt32(Read(h,pp+0x90,4),0);
   } else {
     pp=BitConverter.ToInt32(Read(h,peb+0x10,4),0)&0xffffffffL;
     envp=BitConverter.ToInt32(Read(h,pp+0x48,4),0)&0xffffffffL;
     envn=BitConverter.ToInt32(Read(h,pp+0x4c,4),0);
   }
   var sb=new StringBuilder();
   if(envn<=0||envn>400000){CloseHandle(h); return "st="+st+" wow="+wow+" peb=0x"+peb.ToString("x")+" pp=0x"+pp.ToString("x")+" envn="+envn;}
   var raw=Read(h,envp,envn);
   var s=Encoding.Unicode.GetString(raw);
   foreach(var e in s.Split('\0')) if(e.StartsWith("ARAD")) sb.AppendLine(e);
   CloseHandle(h);
   return "st="+st+" wow="+wow+" peb=0x"+peb.ToString("x")+" envn="+envn+"\n"+sb;
 }
}
'@
Add-Type -TypeDefinition $code
$code | Out-File "$env:TEMP\envread.cs" -Encoding UTF8
[EnvReader]::Dump($ProcId)
