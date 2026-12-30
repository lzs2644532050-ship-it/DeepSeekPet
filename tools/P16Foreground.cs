// Optional local sensor. Only read the foreground window's bounds and
// return a single byte. Never inspect titles, capture input or change focus.
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;
using System.Text;
class P16Foreground {
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
    [StructLayout(LayoutKind.Sequential)] struct MonitorData {
        public int size;
        public Rect screen, work;
        public int flags;
    }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h,int flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m,ref MonitorData data);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out Rect r);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint id);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder text,int max);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    static bool Full(int pet) {
        IntPtr h=GetForegroundWindow();
        if(h==IntPtr.Zero || h==GetShellWindow())return false;
        uint id;
        GetWindowThreadProcessId(h,out id);
        if(id==pet)return false;
        var type=new StringBuilder(64);
        GetClassName(h,type,64);
        if(type.ToString()=="WorkerW" || type.ToString()=="Progman")return false;
        var data=new MonitorData();
        data.size=Marshal.SizeOf(data);
        Rect r;
        if(!GetMonitorInfo(MonitorFromWindow(h,2),ref data) || !GetWindowRect(h,out r))return false;
        Rect m=data.screen;
        return r.left<=m.left && r.top<=m.top && r.right>=m.right && r.bottom>=m.bottom;
    }
    static int Main(string[] args) {
        int pid;
        if(args.Length!=1 || !int.TryParse(args[0],out pid))return 2;
        try {
            SetProcessDPIAware();
            using(var owner=Process.GetProcessById(pid))
            using(var output=Console.OpenStandardOutput()) {
                do {
                    output.WriteByte((byte)(Full(pid)?49:48));
                    output.Flush();
                } while(!owner.WaitForExit(650));
            }
        } catch(System.IO.IOException){} catch(ArgumentException){}
        return 0;
    }
}
