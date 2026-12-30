# Compile an isolated variant of the old P16D fixture. Only that blank form
# is repositioned. A covered ledge must still be rejected in production.
function New-P19TestForm([string]$Tools,[string]$OutputFile) {
    $source=Get-Content -Raw -Encoding utf8 -LiteralPath "$Tools\P16DTestWindow.cs"
    $source=$source.Replace('    void Report() {',@'
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h,IntPtr order,int x,int y,int w,int height,uint flags);
    void Report() {
        if(!IsDisposed && IsHandleCreated && WindowState!=FormWindowState.Minimized)
            SetWindowPos(Handle,new IntPtr(-1),0,0,0,0,0x13);
'@)
    if(!$source.Contains('SetWindowPos(Handle')){throw 'Unexpected test window source'}
    $file=[IO.Path]::ChangeExtension($OutputFile,'cs')
    $source | Set-Content -LiteralPath $file -Encoding utf8BOM
    $compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    & $compiler /nologo /optimize+ /target:winexe /reference:System.Drawing.dll /reference:System.Windows.Forms.dll "/out:$OutputFile" $file
    if($LASTEXITCODE){throw 'Fixture build failed'}
}
