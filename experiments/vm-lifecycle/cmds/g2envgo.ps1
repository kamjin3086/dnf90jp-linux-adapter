$code=@'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class ER4 {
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
   long env=BitConverter.ToInt64(Read(h,pp+0x90,8),0);
   long esize=BitConverter.ToInt64(Read(h,pp+0x98,8),0);
   var sb=new StringBuilder(); sb.AppendLine("pp=0x"+pp.ToString("x")+" env=0x"+env.ToString("x")+" size="+esize);
   if(esize<=0||esize>500000) return sb.ToString()+"bad";
   var raw=Read(h,env,(int)esize);
   var s=Encoding.Unicode.GetString(raw);
   foreach(var e in s.Split('\0')) if(e.Length>0 && (e.StartsWith("ARAD")||e.Contains("secure")||e.Contains("route")||e.Contains("ROUTE")||e.Contains("Secure")||e.Contains("CONTROL")||e.Contains("ENDPOINT"))) sb.AppendLine("VAR|"+e);
   return sb.ToString();
 }
}
'@
Add-Type -TypeDefinition $code
foreach($n in "arad-control","arad-launcher-gui","ARADServer"){
  $p=(Get-Process $n -EA SilentlyContinue|Select -First 1).Id
  if($p){ "== $n pid=$p"; [ER4]::Dump($p) }
}
