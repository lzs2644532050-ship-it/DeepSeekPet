#requires -Version 7.0
param(
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z][A-Za-z0-9_]*$')][string]$Run,
    [switch]$Perf,
    [Parameter(Mandatory)][string]$Godot
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$project=Join-Path $root 'godot'
$Godot=(Resolve-Path -LiteralPath $Godot).Path
& "$PSScriptRoot\build_helpers.ps1"
$base=Join-Path $root 'evidence\P19'
[void][IO.Directory]::CreateDirectory($base)
$target=Join-Path $base $Run
if((Test-Path -LiteralPath $target) -or (Get-ChildItem -LiteralPath $base -File -Filter "$Run.*")){throw 'Use a new run name'}
$console=Join-Path (Split-Path $Godot) (([IO.Path]::GetFileNameWithoutExtension($Godot))+'_console.exe')
$roaming=$env:APPDATA
$local=$env:LOCALAPPDATA
$work=Join-Path ([IO.Path]::GetTempPath()) ("PetP16D_"+[guid]::NewGuid().ToString('N'))
$p=$null
try {
    $env:APPDATA=Join-Path $work 'profile'
    $env:LOCALAPPDATA=Join-Path $work 'local'
    $data=Join-Path $env:APPDATA 'Godot\app_userdata\DeepSeekPet'
    [void][IO.Directory]::CreateDirectory($data)
    [void][IO.Directory]::CreateDirectory($env:LOCALAPPDATA)
    $fixture=Join-Path $data 'desktop_p18.cfg'
    @('[pet]','version=1','edge=640','pin=true','follow=false','expression=6','tail_b=true','autonomy=false','auto_sleep=false','special=true','secondary_motion=2','activity_level=2','sleep_seconds=300','physics_mode=0','physics_strength=1','activity_mode=0','rotation=Vector2(0.72, 0)') | Set-Content -LiteralPath $fixture -Encoding utf8NoBOM
    $hash=(Get-FileHash -LiteralPath $fixture).Hash
    $form=Join-Path $work 'P16DTestWindow.exe'
    . "$PSScriptRoot\p19\New-TestForm.ps1"
    New-P19TestForm $PSScriptRoot $form
    & $console --headless --path $project --import *> "$target.import.log"
    if ($LASTEXITCODE -or (Select-String -Path "$target.import.log" -Pattern 'ERROR:')){throw 'Import failed'}
    & $console --headless --path $project --check-only --script res://scripts/p19_review.gd *>> "$target.import.log"
    if ($LASTEXITCODE -or (Select-String -Path "$target.import.log" -Pattern 'ERROR:')){throw 'Review script did not compile'}
    $phases=if($Perf){@('perf')}else{@('initial','restore')}
    foreach ($phase in $phases) {
        $log="$target.$phase"
        $params=@('--path',('"'+$project+'"'),'--rendering-driver','d3d12','--quit-after','9800','--script',('"'+$PSScriptRoot+'\test_p19_view.gd"'),'--','--p19-review',$Run,$phase,('"'+$form+'"'))
        $p=Start-Process -FilePath $Godot -ArgumentList $params -PassThru -WindowStyle Hidden -RedirectStandardOutput "$log.log" -RedirectStandardError "$log.stderr.log"
        if(!$p.WaitForExit(250000)){throw "Timeout $log"}
        $content=Get-Content "$log.log" -Raw
        if ($content -match 'ERROR:|FAILED' -or $p.ExitCode -or (Get-Item "$log.stderr.log").Length -or $content -notmatch 'P19_VIEW_OK' -or $content -notmatch 'D3D12'){throw "See $log.log and $log.stderr.log"}
        if ((Get-FileHash -LiteralPath $fixture).Hash -ne $hash){throw 'P18 fixture changed'}
        Copy-Item -LiteralPath "$data\desktop_1_1.cfg" -Destination "$target\$phase.cfg"
        Get-Content "$log.log" -Tail 6
    }
    "P18 fixture SHA256 unchanged $hash" | Set-Content "$target\migration.log"
} finally {
    if($p -and !$p.HasExited){[void]$p.CloseMainWindow();[void]$p.WaitForExit(2500)}
    $env:APPDATA=$roaming
    $env:LOCALAPPDATA=$local
}
