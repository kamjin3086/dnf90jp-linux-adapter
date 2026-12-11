$ProcId=(Get-Process ARAD -EA SilentlyContinue|Select -First 1).Id
if(-not $ProcId){"no client";exit}
$code=@'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class ER2 {
 [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int a,bool i,int p);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h,IntPtr b,byte[] o,int s,out IntPtr r);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [StructLayout(LayoutKind.Sequential)] struct PBI { public IntPtr a; public IntPtr Peb; public IntPtr c; public IntPtr d; public IntPtr e; public IntPtr f; }
 [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h,int c,ref PBI o,int l,out int r);
 static byte[] Read(IntPtr h,long a,int n){ var b=new byte[n]; IntPtr r; ReadProcessMemory(h,(IntPtr)a,b,n,out r); return b; }
 public static string Dump(int pid){
   var h=OpenProcess(0x410,false,pid);
   var pbi=new PBI(); int ret; NtQueryInformationProcess(h,0,ref pbi,Marshal.SizeOf(pbi),out ret);
   long peb=pbi.Peb.ToInt64();
   long pp=BitConverter.ToInt32(Read(h,peb+0x20,4),0)&0xffffffffL;  // try PEB32+0x20 first? no: PEB32 ProcessParameters=0x10
   long pp2=BitConverter.ToInt32(Read(h,peb+0x10,4),0)&0xffffffffL;
   var sb=new StringBuilder(); sb.AppendLine("pp@0x20=0x"+pp.ToString("x")+" pp@0x10=0x"+pp2.ToString("x"));
   foreach(var basepp in new[]{pp,pp2}){
     if(basepp==0) continue;
     var blk=Read(h,basepp,0x100);
     for(int off=4; off<0x100; off+=4){
       long cand=BitConverter.ToInt32(blk,off)&0xffffffffL;
       if(cand<0x10000||cand>0x7fff0000) continue;
       var head=Read(h,cand,40);
       // env block typically starts with "=" vars or ALLUSERSPROFILE; check printable utf16 with '='
       try{ var s=Encoding.Unicode.GetString(head);
         if(s.Length>8 && s.IndexOf('=')>0 && s.IndexOf('=')<25 && s[0]!='\0' && s.IndexOf('\u0001')<0){
           var big=Read(h,cand,65536);
           var full=Encoding.Unicode.GetString(big);
           int end=full.IndexOf("\0\0", StringComparison.Ordinal);
           if(end>0){ var env=full.Substring(0,end);
             var lines=env.Split('\0');
             sb.AppendLine("FOUND basepp=0x"+basepp.ToString("x")+" off=0x"+off.ToString("x")+" envp=0x"+cand.ToString("x")+" len="+env.Length);
             foreach(var l in lines) if(l.StartsWith("ARAD")) sb.AppendLine("VAR|"+l);
             CloseHandle(h); return sb.ToString();
           }
         }
       }catch{}
     }
   }
   CloseHandle(h); return sb.ToString()+"not found";
 }
}
'@
Add-Type -TypeDefinition $code
[ER2]::Dump($ProcId)
