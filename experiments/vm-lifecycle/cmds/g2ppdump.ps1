$code=@'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class ER3 {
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
   var sb=new StringBuilder();
   sb.AppendLine("peb=0x"+peb.ToString("x")+" pp=0x"+pp.ToString("x"));
   // read the first 0x100 bytes of RTL_USER_PROCESS_PARAMETERS and dump each 8-byte slot: as u64 ptr + attempted strings
   var blk=Read(h,pp,0x100);
   for(int off=0;off<0x100;off+=8){
     long v=BitConverter.ToInt64(blk,off);
     string note="";
     if(v>0x1000 && v<0x7ffffffeffffL){
       var t=Read(h,v,64);
       try{ var s=Encoding.Unicode.GetString(t); var cut=s.IndexOf('\0'); if(cut>3) note="->\""+s.Substring(0,cut<60?cut:60)+"\""; }catch{}
     }
     if(note!=""||v>0x10000) sb.AppendLine("+0x"+off.ToString("x")+" = 0x"+v.ToString("x")+" "+note);
   }
   return sb.ToString();
 }
}
'@
$ProcId=(Get-Process ARAD -EA SilentlyContinue|Select -First 1).Id
if(-not $ProcId){"no client";exit}
Add-Type -TypeDefinition $code
[ER3]::Dump($ProcId)
