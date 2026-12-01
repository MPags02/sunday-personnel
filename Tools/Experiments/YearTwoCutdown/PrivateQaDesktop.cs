using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public static class PrivateQaDesktop {
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct Startup {
        public int cb;
        public string reserved, desktop, title;
        public int x,y,cx,cy,xb,yb,attributes,flags;
        public short show,reserved2;
        public IntPtr pointer,stdin,stdout,stderr;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct ProcessInfo { public IntPtr process,thread; public int pid,tid; }
    [DllImport("user32",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern IntPtr CreateDesktop(string name,IntPtr dev,IntPtr mode,uint flags,uint access,IntPtr sa);
    [DllImport("user32")] static extern bool CloseDesktop(IntPtr handle);
    [DllImport("user32")] static extern IntPtr GetThreadDesktop(uint id);
    [DllImport("kernel32")] static extern uint GetCurrentThreadId();
    [DllImport("user32",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern bool GetUserObjectInformation(IntPtr handle,int index,StringBuilder name,int length,out int required);
    [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern bool CreateProcess(string exe,StringBuilder cmd,IntPtr pa,IntPtr ta,bool inherit,uint flags,IntPtr env,string cwd,ref Startup start,out ProcessInfo pi);
    [DllImport("kernel32")] static extern bool CloseHandle(IntPtr value);
    public static void Verify(string name) {
        int size; var current=new StringBuilder(256);
        if(!name.StartsWith("SundayPersonnelQA-") ||
           !GetUserObjectInformation(GetThreadDesktop(GetCurrentThreadId()),2,current,512,out size) ||
           current.ToString()!=name) throw new InvalidOperationException("Private desktop identity mismatch");
    }
    [DllImport("kernel32",SetLastError=true)] static extern uint WaitForSingleObject(IntPtr handle,uint milliseconds);
    [DllImport("kernel32",SetLastError=true)] static extern bool GetExitCodeProcess(IntPtr handle,out uint code);
    static ProcessInfo Start(string desktop,string exe,string args) {
        var si=new Startup{desktop=desktop}; si.cb=Marshal.SizeOf(si);
        var command=new StringBuilder("\""+exe+"\" "+args); ProcessInfo pi;
        if(!CreateProcess(exe,command,IntPtr.Zero,IntPtr.Zero,false,0x08000000,IntPtr.Zero,null,ref si,out pi))
            throw new Win32Exception();
        CloseHandle(pi.thread);
        return pi;
    }
    public static Process Game(string name,string exe) {
        Verify(name);
        var child=Start(name,exe,"");
        try { return Process.GetProcessById(child.pid); }
        finally { CloseHandle(child.process); }
    }
    public static int Run(string shell,string args,string name) {
        if(!name.StartsWith("SundayPersonnelQA-")) throw new ArgumentException("Unrecognized private QA desktop");
        var handle=CreateDesktop(name,IntPtr.Zero,IntPtr.Zero,0,511,IntPtr.Zero);
        if(handle==IntPtr.Zero) throw new Win32Exception();
        try {
            var child=Start(name,shell,args);
            try {
                uint code;
                if(WaitForSingleObject(child.process,uint.MaxValue)!=0 || !GetExitCodeProcess(child.process,out code))
                    throw new Win32Exception();
                return unchecked((int)code);
            } finally { CloseHandle(child.process); }
        }
        finally { CloseDesktop(handle); }
    }
}
