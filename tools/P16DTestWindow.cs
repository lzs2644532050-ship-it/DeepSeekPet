// An isolated test application. Commands can move/close only its own form.
// No other window handles enter this test fixture.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Threading;
class LedgeTestForm : Form {
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd,int cmd);
    // A parent's STARTUPINFO can override ShowWindow's first show command.
    // Keep this fixture non-activating from creation. Only show an app surface.
    protected override CreateParams CreateParams {
        get { var p=base.CreateParams; p.ExStyle|=0x08040000; return p; }
    }
    protected override bool ShowWithoutActivation {get {return true;}}
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g=e.Graphics;
        g.Clear(Color.FromArgb(234,243,255));
        g.FillRectangle(Brushes.SteelBlue,0,0,Width,42);
        for(int i=0;i<3;i++)g.FillEllipse(Brushes.AliceBlue,18+20*i,16,10,10);
        g.DrawString("DeepSeekPet    /    P16D    ·    Window test",SystemFonts.MessageBoxFont,Brushes.White,90,10);
    }
    void Report() {
        Console.WriteLine("{0} {1} {2} {3} {4} {5}",Handle.ToInt64(),Left,Top,Width,Height,GetForegroundWindow()==Handle?1:0);
        Console.Out.Flush();
    }
    void Command(string line) {
        if (line=="Q") { Close();return; }
        if (line=="Z") ShowWindow(Handle,7);
        if (line=="R") ShowWindow(Handle,4);
        if (line=="H") Hide();
        if (line.StartsWith("M ")) {
            var parts=line.Split(' ');
            SetBounds(int.Parse(parts[1]),int.Parse(parts[2]),int.Parse(parts[3]),int.Parse(parts[4]));
        }
        Report();
    }
    LedgeTestForm(string[] args) {
        Text="P16D support test";
        FormBorderStyle=FormBorderStyle.None;
        StartPosition=FormStartPosition.Manual;
        TopMost=true;
        ShowInTaskbar=true;
        DoubleBuffered=true;
        SetBounds(int.Parse(args[0]),int.Parse(args[1]),int.Parse(args[2]),int.Parse(args[3]));
    }
    void Listen() {
            Report();
            var reader=new Thread(delegate() {
                try {
                    for (;;) {
                        string line=Console.ReadLine()??"Q";
                        BeginInvoke(new Action<string>(Command),line);
                        if(line=="Q")return;
                    }
                } catch(InvalidOperationException) {}
            });
            reader.IsBackground=true;
            reader.Start();
    }
    [STAThread] static void Main(string[] args) {
        SetThreadDpiAwarenessContext(new IntPtr(-4));
        using(var form=new LedgeTestForm(args)) {
            form.FormClosed+=delegate { Application.ExitThread(); };
            ShowWindow(form.Handle,4);
            form.Listen();
            Application.Run();
        }
    }
}
