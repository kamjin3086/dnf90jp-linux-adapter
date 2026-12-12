$code=@'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class ER5 {
 [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h,IntPtr b,byte[] o,int s,out IntPtr r);
 [StructLayout(LayoutKind.Sequential)] struct PBI { public IntPtr a; public IntPtr Peb; public IntPtr c; public IntPtr d; public IntPtr e; public IntPtr f; }
 [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h,int c,ref PBI o,int l,out int r);
 static byte[] Read(IntPtr h,long a,int n){ var b=new byte[n]; IntPtr r; ReadProcessMemory(h,(IntPtr)a,b,n,out r); return b; }
 static bool LooksEnv(IntPtr h,out string txt){
   txt=null; return false;
 }
 public static string Dump(int pid){
   var h=OpenProcess(0x410,false,pid);
   var pbi=new PBI(); int ret; NtQueryInformationProcess(h,0,ref pbi,Marshal.SizeOf(pbi),out ret);
   long peb=pbi.Peb.ToInt64();
   long pp=BitConverter.ToInt64(Read(h,peb+0x20,8),0);
   var sb=new StringBuilder();
   var blk=Read(h,pp,0x200);
   for(int off=0;off<0x200;off+=8){
     long v=BitConverter.ToInt64(blk,off);
     if(v<0x10000||v>0x7ffffffeffffL) continue;
     var head=Read(h,v,4);
     // env block starts with '=' prefixed drive vars ("=C:") or a NAME= up to ~50 chars
     try{
       var s=Encoding.Unicode.GetString(head);
       if(s[0]!='\0' && s[0]!='"' && s[0]!='\\'){
         var big=Read(h,v,60000);
         var full=Encoding.Unicode.GetString(big);
         int end=full.IndexOf("\0\0",StringComparison.Ordinal);
         if(end>50){
           var env=full.Substring(0,end);
           var lines=env.Split('\0');
           if(lines.Length>3){
             sb.AppendLine("ENV@PP+0x"+off.ToString("x")+" count="+lines.Length);
             foreach(var l in lines) if(l.Length>0) sb.AppendLine("E|"+l);
             return sb.ToString();
           }
         }
       }
     }catch{}
   }
   return sb.ToString()+"env-not-found pp=0x"+pp.ToString("x");
 }
}
'@
Add-Type -TypeDefinition $code
foreach($n in "arad-control"){
  $p=(Get-Process $n -EA SilentlyContinue|Select -First 1).Id
  if($p){ "== $n pid=$p"; [ER5]::Dump($p) }
}
