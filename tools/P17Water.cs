// Present a small premultiplied BGRA surface without a second D3D swapchain.
// The parent supplies the sprite artwork, transforms and owner HWND. No screen
// capture or system input. Only the optional review command returns our own PNG.
using System;
using System.IO;
using System.Threading;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Collections.Concurrent;

sealed class Water : NativeWindow, IDisposable {
    [StructLayout(LayoutKind.Sequential)] struct Header {
        public int size, width, height;
        public short planes, bits;
        public int compression, length, x, y, used, important;
    }
    [StructLayout(LayoutKind.Sequential)] struct Blend {
        public byte op, flags, opacity, alpha;
    }
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr mode);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd,int cmd);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd,IntPtr after,int x,int y,int w,int h,int flags);
    [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr dst,
        ref Point pos,ref Size size,IntPtr src,ref Point origin,int key,ref Blend blend,int flags);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc,ref Header info,int colors,
        out IntPtr pixels,IntPtr section,int offset);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc,IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    readonly IntPtr dc=CreateCompatibleDC(IntPtr.Zero);
    readonly Bitmap[] sprites=new Bitmap[3];
    readonly ImageAttributes attrs=new ImageAttributes();
    readonly ColorMatrix tint=new ColorMatrix();
    readonly Stream output=Console.OpenStandardOutput();
    IntPtr dib, old;
    Bitmap bitmap;
    Graphics g;
    bool shown,pinned;

    Water(IntPtr owner,string[] args) {
        for (int i=0;i<3;i++) {
            using (var stream=new MemoryStream(Convert.FromBase64String(args[2+i])))
            using (var img=Image.FromStream(stream)) sprites[i]=new Bitmap(img);
        }
        CreateHandle(new CreateParams {
            Caption="DeepSeekPet · P17 Water", Parent=owner,
            Style=unchecked((int)0x80000000), // WS_POPUP
            ExStyle=0x08000000|0x80000|0x80|0x20 // no activation, layered, tool, click through
        });
    }
    void FreeSurface() {
        if (g!=null) { g.Dispose(); bitmap.Dispose(); g=null; }
        if (dib!=IntPtr.Zero) { SelectObject(dc,old); DeleteObject(dib); dib=IntPtr.Zero; }
    }
    void Resize(int w,int h) {
        if (bitmap!=null && w==bitmap.Width && h==bitmap.Height) return;
        if (w<1 || h<1 || w>1600 || h>1600) throw new ArgumentOutOfRangeException();
        FreeSurface();
        Header header=new Header { size=40,width=w,height=-h,planes=1,bits=32 };
        IntPtr pixels;
        dib=CreateDIBSection(dc,ref header,0,out pixels,IntPtr.Zero,0);
        if(dib==IntPtr.Zero) throw new InvalidOperationException();
        old=SelectObject(dc,dib);
        bitmap=new Bitmap(w,h,w*4,PixelFormat.Format32bppPArgb,pixels);
        g=Graphics.FromImage(bitmap);
        g.InterpolationMode=InterpolationMode.HighQualityBilinear;
        g.PixelOffsetMode=PixelOffsetMode.HighQuality;
    }
    void Draw(string line) {
        string[] fields=line.Split(' ');
        if (fields.Length<5 || fields.Length>5+48*7 || (fields.Length-5)%7!=0) return;
        var data=Array.ConvertAll(fields,int.Parse);
        Point pt=new Point(data[0],data[1]),zero=Point.Empty;
        Size size=new Size(data[2],data[3]);
        Resize(size.Width,size.Height);
        g.Clear(Color.Transparent);
        for (int i=5;i<data.Length;i+=7) {
            int kind=data[i], w=data[i+3],h=data[i+4];
            if(kind<0 || kind>=sprites.Length || w<=0 || h<=0 || w>320 || h>320) continue;
            var sprite=sprites[kind];
            g.ResetTransform();
            g.TranslateTransform(data[i+1]*.1f,data[i+2]*.1f);
            g.RotateTransform(data[i+5]*.1f);
            tint.Matrix33=data[i+6]/255f;
            attrs.SetColorMatrix(tint);
            var rect=new Rectangle(-(int)Math.Round(w*(kind==0?.575:.5)),-h/2,w,h);
            g.DrawImage(sprite,rect,0,0,sprite.Width,sprite.Height,GraphicsUnit.Pixel,attrs);
        }
        g.Flush(FlushIntention.Sync);
        var blend=new Blend { opacity=255,alpha=1 };
        if(!UpdateLayeredWindow(Handle,IntPtr.Zero,ref pt,ref size,dc,ref zero,0,ref blend,2))
            throw new InvalidOperationException();
        bool pin=data[4]!=0;
        if(!shown || pinned!=pin) {
            // Raise this surface only, without activation or reordering its owner.
            if(!SetWindowPos(Handle,new IntPtr(pin?-1:-2),0,0,0,0,0x200|0x40|0x10|3))
                throw new InvalidOperationException();
            pinned=pin;
            shown=true;
        }
    }
    void Reply(byte[] bytes) {
        output.Write(BitConverter.GetBytes(bytes.Length),0,4);
        output.Write(bytes,0,bytes.Length);
        output.Flush();
    }
    void Run(bool review) {
        var queue=new BlockingCollection<string>(4);
        var input=new Thread(delegate() {
            try {
                string line;
                while((line=Console.ReadLine())!=null) queue.Add(line);
            } catch(IOException) {} finally { queue.CompleteAdding(); }
        });
        input.IsBackground=true;
        input.Start();
        Reply(BitConverter.GetBytes(Handle.ToInt64()));
        while (!queue.IsCompleted) {
            Application.DoEvents();
            string line;
            if (!queue.TryTake(out line,shown?12:60)) continue;
            if(line=="H") { ShowWindow(Handle,0); shown=false; }
            else if(line=="P" && review && bitmap!=null) {
                using (var buf=new MemoryStream()) {bitmap.Save(buf,ImageFormat.Png); Reply(buf.ToArray());}
            } else if(line=="Q") break;
            else Draw(line);
        }
    }
    public void Dispose() {
        FreeSurface();
        DeleteDC(dc);
        attrs.Dispose();
        foreach(var s in sprites) s.Dispose();
        DestroyHandle();
    }
    [STAThread] static int Main(string[] args) {
        try {
            if(args.Length!=6) return 2;
            SetThreadDpiAwarenessContext(new IntPtr(-4));
            var owner=new IntPtr(long.Parse(args[1]));
            uint pid;
            if(GetWindowThreadProcessId(owner,out pid)==0 || pid!=uint.Parse(args[0])) return 3;
            using(var w=new Water(owner,args)) w.Run(args[5]=="review");
            return 0;
        } catch(Exception e) { Console.Error.WriteLine(e.Message); return 4; }
    }
}
