$code=@'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class ER7 {
 [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h,IntPtr b,byte[] o,int s,out IntPtr r);
 [StructLayout(LayoutKind.Sequential)] struct PBI { public IntPtr a; public IntPtr Peb; public IntPtr c; public IntPtr d; public IntPtr e; public IntPtr f; }
 [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h,int c,ref PBI o,int l,out int r);
 static byte[] Read(IntPtr h,long a,int n){ var b=new byte[n]; IntPtr r; ReadProcessMemory(h,(IntPtr)a,b,n,out r); return b; }
 static bool EnvLike(IntPtr h,long v,out string[] lines){
   lines=null;
   if(v<0x10000||v>0x7ffffffeffffL) return false;
   var s=Encoding.Unicode.GetString(Read(h,v,65536));
   int d=s.IndexOf("\0\0",StringComparison.Ordinal);
   if(d<200) return false;
   var ls=s.Substring(0,d).Split('\0');
   int eq=0; foreach(var l in ls) if(l.IndexOf('=')>0) eq++;
   if(ls.Length>=6 && eq>=5){ lines=ls; return true; }
   return false;
 }
 public static string Dump(int pid){
   var h=OpenProcess(0x410,false,pid);
   var pbi=new PBI(); int ret; NtQueryInformationProcess(h,0,ref pbi,Marshal.SizeOf(pbi),out ret);
   long peb=pbi.Peb.ToInt64();
   long pp=BitConverter.ToInt64(Read(h,peb+0x20,8),0);
   var sb=new StringBuilder();
   var blk=Read(h,pp,0x100);
   for(int off=0;off<0x100;off+=8){
     long v=BitConverter.ToInt64(blk,off);
     string[] ls; if(EnvLike(h,v,out ls)){
       sb.AppendLine("ENV at PP+0x"+off.ToString("x")+" ptr=0x"+v.ToString("x")+" count="+ls.Length);
       foreach(var l in ls) if(l.Length>0) sb.AppendLine("E|"+l);
       return sb.ToString();
     }
   }
   return "no-env-block pp=0x"+pp.ToString("x");
 }
}
'@
Add-Type -TypeDefinition $code
$p=(Get-Process arad-control -EA SilentlyContinue|Select -First 1).Id
if(-not $p){"no client";exit}
"client=$p"
[ER7]::Dump($p)
