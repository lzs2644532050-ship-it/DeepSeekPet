// Windows/D3D12 bubble viewport only. Never modify the character HWND.
using System;
using System.Text;
using System.Runtime.InteropServices;
class P16Wake {
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w,out uint pid);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr w,StringBuilder b,int size);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr w,int index);
    [DllImport("user32.dll")] static extern int SetWindowLongW(IntPtr w,int index,int value);
    const int Ex=-20, Transparent=0x20, Layered=0x80000, NoActivate=0x8000000;
    static int Main(string[] args) {
        long handle;
        uint expected, pid;
        if(args.Length!=2 || !uint.TryParse(args[0],out expected) || !long.TryParse(args[1],out handle)) return 1;
        IntPtr w=new IntPtr(handle);
        var name=new StringBuilder(96);
        if(GetWindowThreadProcessId(w,out pid)==0 || pid!=expected || GetWindowText(w,name,96)==0 ||
           !name.ToString().StartsWith("DeepSeekPet \u00b7 \u6c34\u6ce1",StringComparison.Ordinal))return 2;
        int style=GetWindowLongW(w,Ex);
        if((style & NoActivate)==0)return 3;
        const int flags=Transparent|Layered;
        if(SetWindowLongW(w,Ex,style|flags)==0)return 4;
        return (GetWindowLongW(w,Ex)&flags)==flags?0:5;
    }
}
