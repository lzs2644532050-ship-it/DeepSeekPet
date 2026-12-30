#requires -Version 7.0
[CmdletBinding()]
param([string]$Destination = $PSScriptRoot)

$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'The desktop helpers require Windows.' }
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path -LiteralPath $compiler)) { throw 'Install .NET Framework 4.x for Windows x64.' }
[void][IO.Directory]::CreateDirectory($Destination)
foreach ($tool in 'P16Foreground','P16Wake','P16DWindows','P17Water') {
    $refs = if ($tool -eq 'P17Water') { @('/reference:System.Drawing.dll', '/reference:System.Windows.Forms.dll') } else { @() }
    $out = Join-Path $Destination "$tool.exe"
    & $compiler /nologo /optimize+ /target:winexe /codepage:65001 @refs "/out:$out" "$PSScriptRoot\$tool.cs"
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $out)) { throw "Compile failed for $tool" }
    Write-Host "Compiled $tool"
}
