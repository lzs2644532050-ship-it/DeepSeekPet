#requires -Version 7.0
# Test the ZIP, without a project, editor or user profile. Messages only
# target the process started here. Never move or click the system pointer.
param(
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z][A-Za-z0-9_-]*$')][string]$Run,
    [ValidateSet('basic','features','migration','water')][string]$Suite='basic',
    [string]$BuildRoot = (Join-Path (Split-Path $PSScriptRoot) 'dist')
)
$ErrorActionPreference = 'Stop'
$archive = (Resolve-Path -LiteralPath $Package).Path
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
if ($hash -ne (Get-Content "$archive.sha256" -Raw).Split(' ')[0]) { throw 'ZIP checksum failed' }
$test = Join-Path $BuildRoot "test_$Run"
if (Test-Path -LiteralPath $test) { throw 'Select an unused test name' }
$folder = Join-Path $test '独立 测试'
[IO.Compression.ZipFile]::ExtractToDirectory($archive,$folder)
$dist = Join-Path $folder ([IO.Path]::GetFileNameWithoutExtension($archive))
$binary = Join-Path $dist 'DeepSeekPet.exe'
$files = @(Get-ChildItem -LiteralPath $dist -File -Recurse)
if ($files.Count -ne 10 -or !(Test-Path -LiteralPath "$dist\LICENSE") -or !(Test-Path -LiteralPath "$dist\ASSETS.md")) { throw 'Unexpected package contents' }
foreach ($file in $files) {
    $originalFile = Join-Path ([IO.Path]::ChangeExtension($archive,$null)) ([IO.Path]::GetRelativePath($dist,$file.FullName))
    if ((Get-FileHash -LiteralPath $originalFile).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
        throw "Content mismatch $($file.Name)"
    }
}
$log = Join-Path $test 'test.log'
function Write-TestLine([string]$Line) {
    $Line | Tee-Object -FilePath $log -Append
}
Write-TestLine "ZIP SHA256 $hash / all 10 files match / Chinese path with spaces"

Add-Type -Path "$PSScriptRoot\p19\WindowCheck.cs"
function Find-Companion([string]$Name) {
    Get-Process -Name $Name -ErrorAction SilentlyContinue |
        Where-Object {$_.Path -eq "$dist\runtime\$Name.exe"} | Select-Object -First 1
}
function Wait-Companion([string]$Name,[int]$Timeout=4000) {
    $watch=[Diagnostics.Stopwatch]::StartNew()
    do {
        $proc=Find-Companion $Name
        if($proc){Write-TestLine "$Name launched from extracted runtime" | Out-Host;return $proc}
        Start-Sleep -Milliseconds 35
    } while($watch.ElapsedMilliseconds -lt $Timeout)
    throw "$Name not started"
}
function Invoke-FeatureChecks {
    $sensor=Wait-Companion 'P16Foreground'
    if ($Suite -eq 'water') {
        # Use sleep bubbles for the native water helper. A synthetic mouse press
        # away from the real cursor is intentionally disarmed by drag protection.
        [Pet19WindowCheck]::Key($hwnd,$child.Id,0x53)
        $water=Wait-Companion 'P17Water' 15500
        Start-Sleep -Milliseconds 1600
        if ($water.HasExited) { throw 'Water helper closed early' }
        [Pet19WindowCheck]::Key($hwnd,$child.Id,0x53)
        Wait-PetTitle '*待机' 6500
        Write-TestLine 'Sleep bubbles, wake OK'
        if(!$water.WaitForExit(29000)){throw 'Idle water process not reclaimed'}
        Write-TestLine 'Idle overlay released'
        [Pet19WindowCheck]::Key($hwnd,$child.Id,0x53)
        $fresh=Wait-Companion 'P17Water' 15500
        if ($fresh.Id -eq $water.Id){throw 'Water helper failed to relaunch'}
        Write-TestLine 'Overlay restarted on next sleep'
        return
    }
    $script:fixture=New-TestLedge
    Start-Sleep -Milliseconds 400
    [Pet19WindowCheck]::RightClick($hwnd,$child.Id)
    Start-Sleep -Milliseconds 500
    $popup=[Pet19WindowCheck]::Menu($hwnd,$child.Id)
    if($popup -eq [IntPtr]::Zero){throw 'Menu absent'}
    # Pause, Close, Interaction, Activity.
    foreach ($i in 1..4){ [Pet19WindowCheck]::Key($popup,$child.Id,9) }
    [Pet19WindowCheck]::Key($popup,$child.Id,13)
    Start-Sleep -Milliseconds 350
    $tab=[Pet19WindowCheck]::Swatch($popup,$child.Id,149,84)
    $action=[Pet19WindowCheck]::Swatch($popup,$child.Id,306,374)
    Write-TestLine "Activity button + action swatches $tab and $action"
    # Settings, activity, level, range, rectangle, expedition.
    foreach ($i in 1..6){[Pet19WindowCheck]::Key($popup,$child.Id,9)}
    Start-Sleep -Milliseconds 160
    [Pet19WindowCheck]::Key($popup,$child.Id,13)
    Start-Sleep -Milliseconds 380
    $list=[Pet19WindowCheck]::Popup($hwnd,$child.Id,90,325)
    if ($list -eq [IntPtr]::Zero) {
        $list=$popup
        Write-TestLine "Dropdown routed through settings HWND"
    }
    $b=[Pet19WindowCheck]::Bounds($list)
    Write-TestLine "List window $($b.r-$b.l) x $($b.b-$b.t)"
    foreach ($i in 1..3){[Pet19WindowCheck]::Key($list,$child.Id,0x28)}
    [Pet19WindowCheck]::Key($list,$child.Id,0x0D)
    Start-Sleep -Milliseconds 260
    [Pet19WindowCheck]::Key($popup,$child.Id,9)
    [Pet19WindowCheck]::Key($popup,$child.Id,13)
    $ledge=Wait-Companion 'P16DWindows'
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $wake=$false
    do {
        $title=[Pet19WindowCheck]::Title($hwnd)
        $bubbles=[Pet19WindowCheck]::Popup($hwnd,$child.Id,630,650)
        if ($bubbles -ne [IntPtr]::Zero -and [Pet19WindowCheck]::Through($bubbles,$child.Id)){$wake=$true}
        Start-Sleep -Milliseconds 30
    } while($title -notlike '*停留窗沿*' -and $watch.ElapsedMilliseconds -lt 22000)
    if($title -notlike '*停留窗沿*'){throw "Did not reach ledge $title"}
    $on=[Pet19WindowCheck]::Bounds($hwnd)
    Write-TestLine "Ledge $title / window at $($on.l),$($on.t) / full-size pass-through wake $wake"
    if(!$wake){throw 'Native P16Wake pass-through missing'}
    $fixture.StandardInput.WriteLine('M 226 998 828 360')
    Start-Sleep -Milliseconds 720
    $after=[Pet19WindowCheck]::Bounds($hwnd)
    Write-TestLine "Ledge delta $($after.l-$on.l),$($after.t-$on.t)"
    if([Math]::Abs($after.l-$on.l+114) -gt 2 -or [Math]::Abs($after.t-$on.t+72) -gt 2){throw 'Follow mismatch'}
    $fixture.StandardInput.WriteLine('Q')
    if(!$fixture.WaitForExit(3000)){throw 'Fixture stuck'}
    Wait-PetTitle '*失去支撑*' 3500
    Wait-PetTitle '*待机*' 6000
    if(!$ledge.WaitForExit(3000)){throw 'Window observer not released'}
    $below=[Pet19WindowCheck]::Bounds($hwnd)
    if($below.t -lt $after.t+250){throw 'No fall after loss of support'}
    Write-TestLine "Fall to $($below.l),$($below.t) complete / observer stopped"
}
function New-TestLedge {
    $exe=Join-Path $test 'P16DTestWindow.exe'
    . "$PSScriptRoot\p19\New-TestForm.ps1"
    New-P19TestForm $PSScriptRoot $exe
    $pi=[Diagnostics.ProcessStartInfo]::new($exe,'340 1070 828 360')
    $pi.UseShellExecute=$false
    $pi.WindowStyle='Hidden'
    $pi.CreateNoWindow=$true
    $pi.RedirectStandardInput=$true
    $pi.RedirectStandardOutput=$true
    $pr=[Diagnostics.Process]::Start($pi)
    $line=$pr.StandardOutput.ReadLineAsync()
    if(!$line.Wait(5000) -or $line.Result -notmatch ' 340 1070 828 360 0$'){ $pr.StandardInput.WriteLine('Q');throw 'Bad fixture location or focus' }
    $pr.StandardInput.WriteLine('R')
    return $pr
}
function Wait-PetTitle([string]$Pattern,[int]$Timeout=3000) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $child.Refresh()
        if ($child.HasExited) { throw "Unexpected exit $($child.ExitCode)" }
        $title = if ($hwnd -ne [IntPtr]::Zero) { [Pet19WindowCheck]::Title($hwnd) } else { $child.MainWindowTitle }
        if ($title -like $Pattern) { return }
        Start-Sleep -Milliseconds 60
    } while ($timer.ElapsedMilliseconds -lt $Timeout)
    throw "Timed out waiting for $Pattern. Actual $title"
}
$original = @($env:APPDATA,$env:LOCALAPPDATA,$env:TEMP,$env:TMP)
$ctx = [Pet19WindowCheck]::SetThreadDpiAwarenessContext([IntPtr](-4))
$child = $null
try {
    $env:APPDATA = Join-Path $test 'roaming'
    $env:LOCALAPPDATA = Join-Path $test 'local'
    $env:TEMP = $env:TMP = Join-Path $test 'temp'
    foreach ($path in $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP) { [void][IO.Directory]::CreateDirectory($path) }
    $data=Join-Path $env:APPDATA 'Godot\app_userdata\DeepSeekPet'
    [void][IO.Directory]::CreateDirectory($data)
    $config=Join-Path $data 'desktop_1_1.cfg'
    $extra=@{}
    $phases=@('initial','restore')
    if ($Suite -eq 'migration') {
        $phases=@('old')
        $profile=Join-Path $data 'desktop_p10.cfg'
        @('[pet]','version=1','edge=640','position=Vector2i(182, 144)','pin=true','follow=false','expression=3','tail_b=true','rotation=Vector2(0.65, 0)') | Set-Content -LiteralPath $profile -Encoding utf8NoBOM
        $extra=@{ArgumentList=@('--','--p13-dev','--audit','--p17-review')}
    } elseif ($Suite -in 'features','water') {
        $phases=@('features')
        $profile=Join-Path $data 'desktop_p18.cfg'
        @('[pet]','version=1','edge=640','position=Vector2i(390, 550)','pin=true','follow=false','expression=0','tail_b=false','rotation=Vector2(0, 0)','autonomy=false','auto_sleep=false','allow_fullscreen=true','allow_bubbles=true','activity_mode=0','area_kind=0','secondary_motion=3','special=true') | Set-Content -LiteralPath $profile -Encoding utf8NoBOM
    }
    if($Suite -ne 'basic'){$oldHash=(Get-FileHash -LiteralPath $profile).Hash}
    foreach ($phase in $phases) {
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $hwnd = [IntPtr]::Zero
        $child = Start-Process -FilePath $binary -WorkingDirectory $folder @extra -WindowStyle Hidden -PassThru -RedirectStandardOutput "$test\$phase.stdout" -RedirectStandardError "$test\$phase.stderr"
        Wait-PetTitle 'DeepSeekPet 1.1.0  /*' 30000
        $hwnd = $child.MainWindowHandle
        $bounds = [Pet19WindowCheck]::Bounds($hwnd)
        Write-TestLine "$phase / $($timer.ElapsedMilliseconds) ms to title / $($child.MainWindowTitle) / $($bounds.l),$($bounds.t) size $($bounds.r-$bounds.l)x$($bounds.b-$bounds.t)"
        # _ready sets the title before the first D3D12 frame. Wait for the
        # native cut-out to take effect, even on a cold shader cache.
        $blocked = 0
        $warming = 0
        while ($true) {
            $corner = [Pet19WindowCheck]::Hit($hwnd,32,32)
            if (!$corner -and [Pet19WindowCheck]::Hit($hwnd,320,200)) {break}
            if ($corner) { $blocked++ }
            $warming++
            if ($child.HasExited -or $timer.ElapsedMilliseconds -gt 25000) {throw 'No usable window contour'}
            Start-Sleep -Milliseconds 50
        }
        Write-TestLine "Native contour ready after $($timer.ElapsedMilliseconds) ms / pre-contour corner hits $blocked of $warming after title"
        if ($blocked -gt 0) { throw 'Transparent corner blocked during initial draw' }
        Start-Sleep -Milliseconds 300
        # P9 sets a provisional title before P10 restores saved preferences.
        $child.Refresh()
        $bounds = [Pet19WindowCheck]::Bounds($hwnd)
        Write-TestLine "Ready $([Pet19WindowCheck]::Title($hwnd)) / $($bounds.l),$($bounds.t)"
        $modules = @(($child.Modules | Where-Object ModuleName -Match '^(D3D12(Core)?|vulkan-1)\.dll$').ModuleName)
        Write-TestLine "Graphics modules $($modules -join ', ')"
        if ('d3d12.dll' -notin $modules) { throw 'Direct3D 12 missing' }
        if($phase -eq 'features'){Invoke-FeatureChecks}
        elseif($phase -eq 'old'){
            if($child.MainWindowTitle -notlike '*B*害羞*' -or $bounds.l -ne 182 -or $bounds.t -ne 144 -or $child.MainWindowTitle -like '*测试*'){throw '1.0 migration or development isolation'}
            Write-TestLine '1.0.0 original location and appearance restored. Inspection flags ignored.'
        }
        else{
            if($phase -eq 'initial'){$firstLeft=$bounds.l;$firstTop=$bounds.t}
            if ($phase -eq 'initial') {
                if ($bounds.r-$bounds.l -ne 640) {throw 'Unexpected size at launch'}
                $bad = 0
                foreach ($pt in @(@(320,200,$true),@(320,320,$true),@(32,32,$false),@(289,548,$true),@(320,550,$false),@(600,601,$false),@(417,285,$true),@(160,111,$false))) {
                    $hit = [Pet19WindowCheck]::Hit($hwnd,$pt[0],$pt[1])
                    if ($hit -ne $pt[2]) { $bad++ }
                    Write-TestLine "WindowFromPoint $($pt[0]),$($pt[1]) expected $($pt[2]) actual $hit"
                }
                if ($bad) { throw "Native hit test failures $bad" }
                $counter = [Pet19WindowCheck]::Sample($hwnd,3)
                Write-TestLine "3 s own window hood point (159,223) $counter"
                if ($counter -notmatch '^ok=([1-9][0-9]+) other=0 skip=0$') { throw 'Check hood point' }
                [Pet19WindowCheck]::Key($hwnd,$child.Id,0x41)
                Wait-PetTitle '*歪头'
                [Pet19WindowCheck]::RightClick($hwnd,$child.Id)
                Start-Sleep -Milliseconds 350
                $popup = [Pet19WindowCheck]::Menu($hwnd,$child.Id)
                if ($popup -eq [IntPtr]::Zero) {throw 'Popup not found'}
                Wait-PetTitle '*待机' 4200
                if ([Pet19WindowCheck]::Menu($hwnd,$child.Id) -ne $popup) {throw 'Menu closed early'}
                Write-TestLine 'Right-click popup remained open through tilt -> idle'
                [Pet19WindowCheck]::Key($popup,$child.Id,0x1B)
                Start-Sleep -Milliseconds 300
                if ([Pet19WindowCheck]::Menu($hwnd,$child.Id) -ne [IntPtr]::Zero) {throw 'Popup did not close'}
                [Pet19WindowCheck]::Key($hwnd,$child.Id,0x73)
                Wait-PetTitle '*害羞*'
                [Pet19WindowCheck]::Key($hwnd,$child.Id,0x50)
                Wait-PetTitle '*暂停'
                [Pet19WindowCheck]::Key($hwnd,$child.Id,0x50)
                [Pet19WindowCheck]::Key($hwnd,$child.Id,0x20)
                Wait-PetTitle '*B*害羞*'
                Write-TestLine 'Pause, resume, expression and B tail OK'
                Start-Sleep -Milliseconds 500
            } else {
                if ($bounds.l -ne $firstLeft -or $bounds.t -ne $firstTop -or [Pet19WindowCheck]::Title($hwnd) -notlike '*B*害羞*') {throw 'Preferences not restored'}
                Write-TestLine 'Restored position and expression'
                [Pet19WindowCheck]::Key($hwnd,$child.Id,0x52)
                Wait-PetTitle '*自然微笑*'

            }

        }
        if ($phase -eq 'restore'){[Pet19WindowCheck]::Key($hwnd,$child.Id,0x1B)}
        elseif (!$child.CloseMainWindow()) {throw 'Window close request failed'}
        if (!$child.WaitForExit(8000) -or $child.ExitCode -ne 0) {throw "Failed to exit $phase"}
        $child.WaitForExit()
        if (!(Test-Path -LiteralPath $config)) { throw 'Isolated config missing' }
        if ($phase -eq 'initial') {
            $cfg = Get-Content -LiteralPath $config -Raw
            if (!$cfg.Contains("position=Vector2i($firstLeft, $firstTop)") -or !$cfg.Contains('expression=3')) {throw 'Save failed'}
        }
        if($phase -eq 'old' -or $phase -eq 'features') {
            if((Get-FileHash -LiteralPath $profile).Hash -ne $oldHash){throw 'Old profile modified'}
            $cfg=Get-Content -LiteralPath $config -Raw
            if ($phase -eq 'old' -and ($cfg -notmatch 'tail_b=true' -or $cfg -notmatch 'expression=3' -or $cfg -notmatch 'secondary_motion=2')){throw '1.0.0 settings not inherited'}
            if ($phase -eq 'features' -and ($cfg -notmatch 'secondary_motion=3' -or $cfg -notmatch 'allow_fullscreen=true')){throw 'P18 settings not inherited'}
            Write-TestLine "Migration OK. Source profile SHA256 unchanged $oldHash"
        }
        Copy-Item -LiteralPath $config -Destination "$test\$phase.cfg"
        Write-TestLine "$phase exit=0 settings saved"
        if (Select-String -LiteralPath "$test\$phase.stderr","$test\$phase.stdout" -Pattern 'ERROR:|SCRIPT ERROR:|leaked' -Quiet) {throw 'Error in runtime logs'}
        if (!(Select-String -LiteralPath "$test\$phase.stdout" -Pattern '^D3D12 .*Forward\+' -Quiet)) {throw 'Unexpected rendering driver'}
    }
    Start-Sleep -Milliseconds 600
    foreach($tool in 'P16Wake','P16Foreground','P16DWindows','P17Water'){
        if(Find-Companion $tool){throw "Companion remains after exit: $tool"}
    }
    Write-TestLine "P19_RELEASE_OK $Suite / clean exit"
} finally {
    if ($fixture -and !$fixture.HasExited) { $fixture.StandardInput.WriteLine('Q'); [void]$fixture.WaitForExit(4000) }
    if ($child -and !$child.HasExited) {
        if ($hwnd -ne [IntPtr]::Zero) { [Pet19WindowCheck]::Close($hwnd,$child.Id) } else { [void]$child.CloseMainWindow() }
        [void]$child.WaitForExit(7000)
    }
    [void][Pet19WindowCheck]::SetThreadDpiAwarenessContext($ctx)
    $env:APPDATA,$env:LOCALAPPDATA,$env:TEMP,$env:TMP = $original
}
