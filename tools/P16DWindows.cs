// A read-only geometry source. No window text, input, capture, hooks or window changes.
// S = a front-to-back snapshot; W = validate just the selected identity.
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

class P16DWindows {
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
    delegate bool Visitor(IntPtr hwnd, IntPtr context);
    [DllImport("user32.dll")] static extern bool EnumWindows(Visitor visit,IntPtr context);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h,int cmd);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr h,int index);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int len);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out Rect r);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("dwmapi.dll",EntryPoint="DwmGetWindowAttribute")] static extern int Frame(IntPtr h,int id,out Rect r,int size);
    [DllImport("dwmapi.dll",EntryPoint="DwmGetWindowAttribute")] static extern int Cloaked(IntPtr h,int id,out int c,int size);

    static uint owner;
    static IntPtr shell;
    static readonly StringBuilder name=new StringBuilder(128);
    static readonly StringBuilder result=new StringBuilder();
    static string Geometry(IntPtr h,bool single) {
        uint pid;
        uint thread=GetWindowThreadProcessId(h,out pid);
        if(thread==0 || pid==owner || h==shell || !IsWindowVisible(h) || IsIconic(h))return null;
        int flags=GetWindowLongW(h,-20);
        if((flags&0x80020)==0x80020)return null; // mouse-transparent layered helpers
        int hidden;
        if(Cloaked(h,14,out hidden,4)==0 && hidden!=0)return null;
        Rect r;
        if(Frame(h,9,out r,16)!=0 && !GetWindowRect(h,out r))return null;
        int w=r.right-r.left, height=r.bottom-r.top;
        if(w<=0 || height<=0)return null;
        name.Clear();
        if(GetClassName(h,name,name.Capacity)==0)return null;
        switch(name.ToString()) {
            case "WorkerW":case "Progman":case "Shell_TrayWnd":case "Shell_SecondaryTrayWnd":return null;
        }
        bool app=(flags&0x80)==0 && ((flags&0x08000000)==0 || (flags&0x40000)!=0) && !IsZoomed(h) &&
            (GetWindow(h,4)==IntPtr.Zero || (flags&0x40000)!=0) && w>=80 && height>=48;
        if(single && !app)return null;
        string key=app?h.ToInt64()+"."+pid+"."+thread:"-";
        return key+" "+r.left+" "+r.top+" "+w+" "+height;
    }
    static int Main(string[] args) {
        if(args.Length!=1 || !uint.TryParse(args[0],out owner))return 2;
        SetThreadDpiAwarenessContext(new IntPtr(-4));
        shell=GetShellWindow();
        try {
            string cmd;
            while((cmd=Console.ReadLine())!=null) {
                result.Clear();
                if(cmd=="S") {
                    int count=0;
                    EnumWindows(delegate(IntPtr h,IntPtr ctx) {
                        string item=Geometry(h,false);
                        if(item!=null) {result.Append('|').Append(item);count++;}
                        return count<256;
                    },IntPtr.Zero);
                } else if(cmd.StartsWith("W ",StringComparison.Ordinal)) {
                    long hwnd;
                    string key=cmd.Substring(2);
                    if(!long.TryParse(key.Split('.')[0],out hwnd))break;
                    string item=Geometry(new IntPtr(hwnd),true);
                    if(item!=null && item.StartsWith(key+" ",StringComparison.Ordinal))result.Append('|').Append(item);
                } else break;
                Console.WriteLine(cmd[0]+result.ToString());
                Console.Out.Flush();
            }
        } catch(IOException) {}
        return 0;
    }
}
