#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [switch]$Dev
)
$ErrorActionPreference = 'Stop'
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$project = Join-Path (Split-Path $PSScriptRoot) 'godot'
$version = (& $Godot --version | Out-String).Trim()
if ($version -notlike '4.8.stable*') { throw "Use the Godot 4.8 stable Windows console executable. Found $version" }
& "$PSScriptRoot\build_helpers.ps1"
& $Godot --headless --path $project --import
if ($LASTEXITCODE) { throw 'Godot import failed' }
$launch = @('--rendering-driver', 'd3d12', '--path', $project)
if ($Dev) { $launch += @('--', '--p13-dev', '--p19-dev') }
& $Godot @launch
if ($LASTEXITCODE) { throw "DeepSeekPet exited with code $LASTEXITCODE" }
