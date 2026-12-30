# Run each inherited suite with the P19 scene and separate test data.
#requires -Version 7.0
param(
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z][A-Za-z0-9_]*$')][string]$Run,
    [Parameter(Mandatory)][string]$Godot,
    [string]$Blender
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$project=Join-Path $root 'godot'
$Godot=(Resolve-Path -LiteralPath $Godot).Path
$target=Join-Path $root "evidence\P19\$Run"
if (Test-Path -LiteralPath $target) {throw 'Use a new run name'}
[void][IO.Directory]::CreateDirectory($target)
$base=Join-Path ([IO.Path]::GetTempPath()) ('PetP19Logic_'+[guid]::NewGuid().ToString('N'))
$roaming=$env:APPDATA
$local=$env:LOCALAPPDATA
try {
    $env:APPDATA=Join-Path $base 'import'
    $env:LOCALAPPDATA=Join-Path $base 'local'
    [void][IO.Directory]::CreateDirectory($env:APPDATA)
    [void][IO.Directory]::CreateDirectory($env:LOCALAPPDATA)
    & $Godot --headless --path $project --import *> "$target\import.log"
    if ($LASTEXITCODE -or (Select-String -Path "$target\import.log" -Pattern 'ERROR:')) {throw 'Import failed'}
    $suites=@(
        @('p16d','P16D_TEST_OK'),
        @('p17_state','P17_STATE_OK'),
        @('p16','P16_TEST_OK'),
        @('p18','P18_TEST_OK'),
        @('p19','P19_TEST_OK')
    )
    foreach ($case in $suites) {
        $phase,$marker=$case
        $env:APPDATA=Join-Path $base $phase
        [void][IO.Directory]::CreateDirectory($env:APPDATA)
        $script=Join-Path $PSScriptRoot "test_$phase.gd"
        $log=Join-Path $target "$phase.log"
        & $Godot --headless --path $project --script $script -- --p13-dev $target *> $log
        if ($LASTEXITCODE -or (Select-String -Path $log -Pattern 'ERROR:|FAILED') -or !(Select-String -Path $log -Pattern $marker)) {throw "See $log"}
        Get-Content -LiteralPath $log -Tail 1
    }
    if ($Blender) {
        $log=Join-Path $target 'geometry.log'
        & $Blender --background --factory-startup -noaudio --disable-autoexec "$root\blender\P15_rig.blend" --python-exit-code 3 --python "$PSScriptRoot\check_p18.py" -- "$target\samples.json" *> $log
        if ($LASTEXITCODE -or !(Select-String -Path $log -Pattern 'P18_GEOMETRY_OK')){throw "See $log"}
        Get-Content -LiteralPath $log -Tail 6
    }
} finally {
    $env:APPDATA=$roaming
    $env:LOCALAPPDATA=$local
}
