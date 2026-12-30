#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z][A-Za-z0-9_-]*$')][string]$Run,
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$TemplateArchive,
    [string]$BuildRoot = (Join-Path (Split-Path $PSScriptRoot) 'dist')
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root 'godot'
$resources = Join-Path $PSScriptRoot 'p19'
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$build = Join-Path ([IO.Path]::GetFullPath($BuildRoot)) $Run
$stage = Join-Path $build 'godot'
$name = 'DeepSeekPet-1.1.0-Windows-x64'
$dest = Join-Path $build $name
$templates = Join-Path $build 'roaming\Godot\export_templates\4.8.stable'
$archive = (Resolve-Path -LiteralPath $TemplateArchive).Path
# https://github.com/godotengine/godot-builds/releases/download/4.8-stable/SHA512-SUMS.txt
$expected = '1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307'
if (Test-Path -LiteralPath $build) { throw 'Select an unused -Run name' }
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA512).Hash -ne $expected) {
    throw 'Godot 4.8 export template checksum failed'
}
$original = @($env:APPDATA,$env:LOCALAPPDATA,$env:TEMP,$env:TMP)
function Invoke-ExportStep([string]$Step, [string[]]$Arguments) {
    $log = Join-Path $build "$Step.log"
    & $Godot --headless --path $stage @Arguments *> $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'ERROR:|SCRIPT ERROR:|Parse Error|Failed to load' -Quiet)) {
        Get-Content -LiteralPath $log -Tail 16
        throw "Godot step failed, see $log"
    }
}
try {
    $env:APPDATA = Join-Path $build 'roaming'
    $env:LOCALAPPDATA = Join-Path $build 'local'
    $env:TEMP = $env:TMP = Join-Path $build 'temp'
    foreach ($path in $templates,$env:LOCALAPPDATA,$env:TEMP,$dest,"$stage\assets","$stage\scenes","$stage\scripts","$stage\shaders") {
        [void][IO.Directory]::CreateDirectory($path)
    }
    $version = (& $Godot --version | Out-String).Trim()
    if ($version -notlike '4.8.stable.official.6b1d9928d*') { throw "Unexpected editor $version" }
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try {
        foreach ($file in 'version.txt','windows_release_x86_64.exe','windows_debug_x86_64.exe') {
            $entry = $zip.GetEntry("templates/$file")
            if (!$entry) { throw "Missing $file" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$templates\$file",$false)
        }
    } finally { $zip.Dispose() }
    if ((Get-Content "$templates\version.txt" -Raw).Trim() -ne '4.8.stable') { throw 'Template version mismatch' }
    @("Godot $version","$archive SHA512 $expected","Preset Windows Desktop x86_64 release","Run $Run") |
        Set-Content "$build\build.log"
    # Fresh import, independent of the development .godot cache, profile and F5 scene.
    $cfg = Get-Content "$src\project.godot" -Raw -Encoding utf8
    if (!$cfg.Contains('scenes/p19_desktop.tscn') -or !$cfg.Contains('driver.windows="d3d12"')) {throw 'Project settings changed'}
    [IO.File]::WriteAllText("$stage\project.godot",$cfg)
    Copy-Item -LiteralPath "$src\whale.svg","$resources\export_presets.cfg" -Destination $stage
    Copy-Item -LiteralPath "$src\assets\P15_rig.glb","$src\assets\P15_rig.glb.import" -Destination "$stage\assets"
    Copy-Item -LiteralPath "$src\scenes\p19_desktop.tscn" -Destination "$stage\scenes"
    # Resolve the runtime graph from the shipping scene. Never copy the
    # development project, cache, other models, replay runners or profiles.
    $pending=[Collections.Generic.Queue[string]]::new()
    $pending.Enqueue('scripts/p19_desktop.gd')
    $copied=[Collections.Generic.HashSet[string]]::new()
    $helpers=[Collections.Generic.HashSet[string]]::new()
    while($pending.Count){
        $item=$pending.Dequeue()
        if(!$copied.Add($item)){continue}
        if($item -notmatch '^(scripts/[a-z0-9_]+\.gd|shaders/[a-z0-9_]+\.gdshader)$' -or $item -match 'review|replay|trial|p16_debug'){
            throw "Unexpected shipping dependency $item"
        }
        $file=Join-Path $src $item
        $gd=[IO.File]::ReadAllText($file).Replace("`r`n","`n")
        if ($item.EndsWith('.gd')) {
            # Only the staged copy is filtered. Do not expose developer
            # switches, trace or replay triggers in the retail package.
            $gd=$gd.Replace('OS.get_cmdline_user_args()', 'PackedStringArray()')
            if($item -eq 'scripts/probe.gd'){
                $gd=$gd -replace '(?m)^        if audit:\n            var test := preload\("res://scripts/replay\.gd"\).new\(\)\n            add_child\(test\)\n',''
            }
            $gd=$gd -replace '(?m)^        add_child\(load\("res://scripts/\w+_review\.gd"\)\.new\(\)\)$','        pass'
            if($item -eq 'scripts/p16_desktop.gd'){
                $gd=$gd -replace '(?ms)^func toggle_debug\(\) -> void:\n.*?(?=^func )',("func toggle_debug() -> void:`n    pass`n`n")
            }
            foreach($tool in 'P16Foreground','P16Wake','P16DWindows','P17Water'){
                $source='ProjectSettings.globalize_path("res://../tools/'+$tool+'.exe").simplify_path()'
                if($gd.Contains($source)){
                    [void]$helpers.Add($tool)
                    $gd=$gd.Replace($source,'OS.get_executable_path().get_base_dir().path_join("runtime/'+$tool+'.exe")')
                }
            }
            if ($gd -match 'OS\.get_cmdline_user_args|res://\.\./|res://scripts/\w+_review\.gd|res://scripts/(replay|p16_debug)\.gd'){
                throw "Inspection dependency in $item"
            }
            foreach($match in [regex]::Matches($gd,'res://((?:scripts|shaders)/[a-zA-Z0-9_]+\.(?:gdshader|gd))"')){
                $pending.Enqueue($match.Groups[1].Value)
            }
        }
        [IO.File]::WriteAllText((Join-Path $stage $item),$gd)
        if(Test-Path -LiteralPath "$file.uid"){Copy-Item -LiteralPath "$file.uid" -Destination (Join-Path $stage "$item.uid")}
    }
    if($helpers.Count -ne 4 -or !$copied.Contains('scripts/p16_picker.gd') -or !$copied.Contains('scripts/p19_dynamics.gd')){throw 'Incomplete runtime graph'}
    $copied | Sort-Object | Set-Content "$build\dependencies.txt" -Encoding utf8NoBOM
    & "$PSScriptRoot\build_helpers.ps1" -Destination "$dest\runtime"
    Add-Content "$build\build.log" "$($copied.Count) scripts and shaders, P15_rig.glb, p19_desktop.tscn, D3D12, $($helpers.Count) native helpers"
    Invoke-ExportStep 'import' @('--import')
    Invoke-ExportStep 'notices' @('--script',"$PSScriptRoot\notices.gd",'--',"$dest\Godot-LICENSES.txt")
    if ((Get-Item "$dest\Godot-LICENSES.txt").Length -lt 10000) {throw 'Missing third-party notices'}
    Invoke-ExportStep 'export' @('--export-release','Windows Desktop',"$dest\DeepSeekPet.exe")
    foreach ($file in 'DeepSeekPet.exe','DeepSeekPet.pck') {
        if ((Get-Item "$dest\$file").Length -lt 1000000) { throw "Invalid $file" }
    }
    $info = (Get-Item "$dest\DeepSeekPet.exe").VersionInfo
    if ($info.ProductName -ne 'DeepSeekPet' -or $info.FileVersion -ne '1.1.0.0' -or $info.ProductVersion -ne '1.1.0.0') { throw 'Windows product metadata missing' }
    Get-Content -LiteralPath "$resources\使用说明.txt" -Encoding utf8 | Set-Content -LiteralPath "$dest\使用说明.txt" -Encoding utf8BOM
    Copy-Item -LiteralPath "$root\LICENSE", "$root\ASSETS.md" -Destination $dest
    $out = "$dest.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory($dest,$out,[IO.Compression.CompressionLevel]::Optimal,$true)
    $hash = (Get-FileHash -LiteralPath $out -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $name.zip" | Set-Content "$out.sha256" -Encoding ascii
    Get-ChildItem $dest -File -Recurse | Sort-Object FullName | ForEach-Object {
        "{0}  {1}  {2}" -f (Get-FileHash -LiteralPath $_.FullName).Hash,$_.Length,[IO.Path]::GetRelativePath($dest,$_.FullName)
    } | Add-Content "$build\build.log"
    Add-Content "$build\build.log" "$hash  $name.zip"
    Get-Content "$build\build.log"
} finally {
    $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP,$env:TMP = $original
}
