using System;
using System.Runtime.InteropServices;
using System.Threading;
public class Pet19WindowCheck {
 [StructLayout(LayoutKind.Sequential)] public struct Pt {public int x,y;}
 [StructLayout(LayoutKind.Sequential)] public struct Box {public int l,t,r,b;}
 [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Box b);
 [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Pt pt);
 [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
 [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h,IntPtr dc);
 [DllImport("gdi32.dll")] static extern uint GetPixel(IntPtr dc,int x,int y);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
 [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr h, uint msg, IntPtr w, IntPtr l);
 [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint code, uint type);
 static void VerifyOwner(IntPtr h,int process){
  uint pid;
  if(h==IntPtr.Zero || GetWindowThreadProcessId(h,out pid)==0 || pid!=process)
   throw new Exception("Window not owned by test process");
 }
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,System.Text.StringBuilder dst,int length);
 public static string Title(IntPtr h){
  var text=new System.Text.StringBuilder(256);
  GetWindowText(h,text,text.Capacity);
  return text.ToString();
 }
 public static void Close(IntPtr h,int process){Message(h,process,0x10,0,0);}
 public static Box Bounds(IntPtr h){
  Box b;
  if(!GetWindowRect(h,out b))throw new Exception("Test window not found");
  return b;
 }
 static void Message(IntPtr h,int process,uint msg,int w,int l){
  VerifyOwner(h,process);
  if(!PostMessageW(h,msg,new IntPtr(w),new IntPtr(l)))throw new Exception("PostMessage failed");
 }
 public static void Key(IntPtr h,int process,int vk){
  int param = 1 | (int)(MapVirtualKeyW((uint)vk,0)<<16);
  Message(h,process,0x100,vk,param);
  Thread.Sleep(60);
  // Escape may have destroyed the popup or the application by now.
  uint pid;
  if(GetWindowThreadProcessId(h,out pid)!=0 && pid==process)
   Message(h,process,0x101,vk,param|unchecked((int)0xc0000000));
 }
 public static void RightClick(IntPtr h,int process){
  int point = 320 | (200<<16);
  Message(h,process,0x204,2,point);
  Thread.Sleep(40);
  Message(h,process,0x205,0,point);
 }
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] static extern IntPtr GetWindowLongPtrW(IntPtr h,int offset);
 delegate bool Each(IntPtr hwnd,IntPtr param);
 [DllImport("user32.dll")] static extern bool EnumThreadWindows(uint thread,Each callback,IntPtr arg);
 public static IntPtr Popup(IntPtr parent,int process,int minWidth,int maxWidth){
  VerifyOwner(parent,process);
  uint id;
  uint thread=GetWindowThreadProcessId(parent,out id);
  IntPtr result=IntPtr.Zero;
  EnumThreadWindows(thread,delegate(IntPtr h,IntPtr unused) {
   uint pid;
   if(h!=parent && GetWindowThreadProcessId(h,out pid)>0 && pid==process && IsWindowVisible(h)){
    Box b; if(GetWindowRect(h,out b) && b.r-b.l>=minWidth && b.r-b.l<=maxWidth && b.b-b.t>=50){result=h;return false;}
   }
   return true;
  },IntPtr.Zero);
  return result;
 }
 public static IntPtr Menu(IntPtr h,int process){ return Popup(h,process,330,450); }
 public static string Swatch(IntPtr h,int process,int x,int y) {
  VerifyOwner(h,process);
  if(!Hit(h,x,y))return "occluded";
  var box=Bounds(h);
  var dc=GetDC(IntPtr.Zero);
  try{return GetPixel(dc,box.l+x,box.t+y).ToString("X6");}finally{ReleaseDC(IntPtr.Zero,dc);}
 }
 public static bool Through(IntPtr h,int process){
  VerifyOwner(h,process);
  return (GetWindowLongPtrW(h,-20).ToInt64()&32)!=0;
 }
 public static bool Hit(IntPtr h,int x,int y) {
  Box b;
  if(!GetWindowRect(h,out b))return false;
  Pt p=new Pt();p.x=b.l+x;p.y=b.t+y;
  return WindowFromPoint(p)==h;
 }
 public static string Sample(IntPtr h,int seconds) {
  int ok=0,other=0,miss=0;
  var clock = System.Diagnostics.Stopwatch.StartNew();
  var dc=GetDC(IntPtr.Zero);
  try{
   while(clock.ElapsedMilliseconds<seconds*1000){
    Box b;
    if (!GetWindowRect(h,out b))break;
    if(b.r-b.l==640 && b.b-b.t==640){
     Pt p=new Pt();
     p.x=b.l+159;p.y=b.t+223;
     if(WindowFromPoint(p)==h){
      uint c=GetPixel(dc,p.x,p.y);
      int r=(int)c&255, g=(int)(c>>8)&255, blue=(int)(c>>16)&255;
      if(r>=60&&r<=110&&g>=75&&g<=130&&blue>=180&&blue<=225) ok++;
      else other++;
     } else miss++;
    }
    Thread.Sleep(3);
   }
  }finally{ ReleaseDC(IntPtr.Zero,dc); }
  return "ok="+ok+" other="+other+" skip="+miss;
 }
}
