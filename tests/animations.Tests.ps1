# Pester tests: window-animation build selection, the reveal band, status font, CLI errors.
BeforeAll {
    $Verb = 'test'
    $root = Split-Path -Parent $PSScriptRoot
    foreach ($f in 'common', 'detect', 'render', 'themes', 'apply', 'animations', 'transition') { . "$root\lib\$f.ps1" }
    $Code = $root
    # Log lines from tests go to a scratch log, never the real one.
    $LogFile = Join-Path $TestDrive 'winarchy.log'
}

Describe 'Window animations' {
    It 'writes only a comment while animations are off' {
        Mock Get-AnimationBuild { @{ exe = 'x' } }
        ConvertTo-AnimationsYaml @{ animations = @{ enabled = $false } } | Should -Match '^# Window animations: off'
    }
    It 'writes Omarchy''s timing when on and built' {
        Mock Get-AnimationBuild { @{ exe = 'x' } }
        $y = ConvertTo-AnimationsYaml @{ animations = @{ enabled = $true; moveMs = 379; openMs = 410; closeMs = 149; workspaceSwitch = $false } }
        $y | Should -Match 'window_move:\s+enabled: true\s+duration_ms: 379'
        $y | Should -Match "easing: 'cubic_bezier\(0.23, 1, 0.32, 1\)'"
        $y | Should -Match 'window_close:[\s\S]*duration_ms: 149'
        $y | Should -Match 'workspace_switch:\s+enabled: false'
    }
    It 'stays off when the build is missing' {
        Mock Get-AnimationBuild { $null }
        ConvertTo-AnimationsYaml @{ animations = @{ enabled = $true } } | Should -Match '^# Window animations: off'
    }
    It 'selects the animation build only when on and built' {
        $p = @{ glazewmOfficial = 'C:\official\glazewm.exe'; glazewmCliOfficial = 'C:\official\cli\glazewm.exe' }
        Mock Get-AnimationBuild { @{ exe = 'C:\anim\glazewm.exe'; cli = 'C:\anim\cli\glazewm.exe' } }
        Mock Get-Config { @{ animations = @{ enabled = $true } } }
        (Get-SelectedGlazeWM $p).exe | Should -Be 'C:\anim\glazewm.exe'
        Mock Get-Config { @{ animations = @{ enabled = $false } } }
        (Get-SelectedGlazeWM $p).exe | Should -Be 'C:\official\glazewm.exe'
        Mock Get-Config { @{ animations = @{ enabled = $true } } }
        Mock Get-AnimationBuild { $null }
        (Get-SelectedGlazeWM $p).cli | Should -Be 'C:\official\cli\glazewm.exe'
    }
    It 'selects Winarchy''s build when chosen and installed, animations first' {
        $p = @{ glazewmOfficial = 'C:\official\glazewm.exe'; glazewmCliOfficial = 'C:\official\cli\glazewm.exe' }
        Mock Get-AnimationBuild { @{ exe = 'C:\anim\glazewm.exe' } }
        Mock Get-ForkBuild { @{ exe = 'C:\fork\glazewm.exe'; cli = 'C:\fork\cli\glazewm.exe' } }
        Mock Get-Config { @{ animations = @{ enabled = $false }; glazewmBuild = 'fork' } }
        (Get-SelectedGlazeWM $p).cli | Should -Be 'C:\fork\cli\glazewm.exe'
        Mock Get-Config { @{ animations = @{ enabled = $true }; glazewmBuild = 'fork' } }
        (Get-SelectedGlazeWM $p).exe | Should -Be 'C:\anim\glazewm.exe'
        Mock Get-Config { @{ animations = @{ enabled = $false }; glazewmBuild = 'official' } }
        (Get-SelectedGlazeWM $p).exe | Should -Be 'C:\official\glazewm.exe'
        Mock Get-Config { @{ animations = @{ enabled = $false }; glazewmBuild = 'fork' } }
        Mock Get-ForkBuild { $null }
        (Get-SelectedGlazeWM $p).exe | Should -Be 'C:\official\glazewm.exe'
    }
}

Describe 'Winarchy''s GlazeWM build' {
    BeforeAll {
        function New-ForkZip {
            $dir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            foreach ($f in 'glazewm.exe', 'glazewm-watcher.exe', 'cli\glazewm.exe', 'LICENSE.md') {
                New-Item -ItemType Directory -Force (Split-Path (Join-Path $dir $f)) | Out-Null
                Set-Content (Join-Path $dir $f) $f
            }
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [IO.Compression.ZipFile]::CreateFromDirectory($dir, "$dir.zip")
            "$dir.zip"
        }
    }
    BeforeEach {
        $ForkRoot = Join-Path $TestDrive 'fork'
        Remove-Item -Recurse -Force $ForkRoot -ErrorAction SilentlyContinue
        $commit = 'a' * 40
        Mock Get-Prebuilt { @{ source = 'Dvitash/glazewm'; commit = $commit; tag = "winarchy-$commit"; url = 'https://x/glazewm-windows-x64.zip'; sha256 = 'AB' } }
    }
    It 'installs the pinned release into a folder of its own commit' {
        $script:zipPath = New-ForkZip
        Mock Save-PinnedFile { Copy-Item $script:zipPath $dest }
        Get-ForkBuild | Should -BeNullOrEmpty
        Install-ForkBuild
        $b = Get-ForkBuild
        $b.exe | Should -Be (Join-Path $ForkRoot "$commit\glazewm.exe")
        Get-Content $b.cli | Should -Be 'cli\glazewm.exe'
        Test-Path (Join-Path $ForkRoot "$commit\LICENSE.md") | Should -BeFalse
    }
    It 'does not count a build of another download (hash) or one missing a file' {
        $script:zipPath = New-ForkZip
        Mock Save-PinnedFile { Copy-Item $script:zipPath $dest }
        Install-ForkBuild
        Remove-Item (Join-Path $ForkRoot "$commit\glazewm-watcher.exe")
        Get-ForkBuild | Should -BeNullOrEmpty
        Install-ForkBuild
        Mock Get-Prebuilt { @{ commit = $commit; url = 'u'; sha256 = 'CD' } }
        Get-ForkBuild | Should -BeNullOrEmpty
    }
    It 'removes only earlier pins nothing runs from' {
        foreach ($d in $commit, 'old1', 'old2') { New-Item -ItemType Directory -Force (Join-Path $ForkRoot $d) | Out-Null }
        Mock Get-Process {}
        Remove-StaleForkBuilds (Join-Path $ForkRoot 'old1\glazewm.exe')
        @(Get-ChildItem $ForkRoot -Directory | ForEach-Object Name | Sort-Object) -join ',' | Should -Be "$commit,old1"
    }
}

Describe 'GlazeWM switch keeps the layout' {
    BeforeAll {
        # A stand-in for the new GlazeWM's CLI: windows 11 and 22 both on workspace 1.
        function fakecli {
            $script:cliCalls.Add($args -join ' ')
            $ws = @(
                @{ name = '1'; isDisplayed = $true; hasFocus = $true; children = @(
                    @{ type = 'window'; handle = 11; id = 'n11'; state = @{ type = 'tiling' } },
                    @{ type = 'split'; children = @(@{ type = 'window'; handle = 22; id = 'n22'; state = @{ type = 'tiling' } }) }) }
                @{ name = '6'; isDisplayed = $true; hasFocus = $false; children = @() })
            switch ($args[1]) {
                'workspaces' { @{ success = $true; data = @{ workspaces = $ws } } | ConvertTo-Json -Depth 10 }
                'focused' { @{ success = $true; data = @{ focused = @{ type = 'window'; handle = 11; id = 'n11' } } } | ConvertTo-Json -Depth 5 }
                default { '{"success":true}' }
            }
        }
    }
    BeforeEach { $script:cliCalls = [Collections.Generic.List[string]]::new() }
    It 'moves each window back to its workspace, then shows and focuses what was' {
        Mock Show-OrphanedWindows { $false }
        $layout = [pscustomobject]@{
            windows = @([pscustomobject]@{ handle = 11; workspace = '1'; state = 'tiling' }, [pscustomobject]@{ handle = 22; workspace = '3'; state = 'floating' }, [pscustomobject]@{ handle = 99; workspace = '2'; state = 'tiling' })
            displayed = @('1', '7'); focusedWorkspace = '1'; focusedHandle = 22
        }
        Restore-GlazeLayout 'fakecli' $layout
        $cmds = @($script:cliCalls | Where-Object { $_ -like 'command*' })
        $cmds | Should -Be @(
            'command --id n22 move --workspace 3',
            'command --id n22 set-floating',
            'command focus --workspace 7',
            'command focus --workspace 1',
            'command focus --container-id n22')
    }
    It 'gives the windows the old GlazeWM left cloaked to the new one, then moves them' {
        $layout = [pscustomobject]@{ windows = @([pscustomobject]@{ handle = 33; workspace = '4'; state = 'tiling' }); displayed = @(); focusedWorkspace = $null; focusedHandle = $null }
        Mock Show-OrphanedWindows { $true }
        Mock Start-Sleep {}
        Restore-GlazeLayout 'fakecli' $layout
        Should -Invoke Show-OrphanedWindows -Times 1 -ParameterFilter { $now.windows.handle -contains 11 }
    }
}

Describe 'Animation build and Defender' {
    BeforeEach {
        $AnimDir = Join-Path $TestDrive 'anim'
        $AnimSrc = Join-Path $TestDrive 'src'
        Remove-Item -Recurse -Force $AnimDir, $AnimSrc -ErrorAction SilentlyContinue
    }
    It 'finds only detections of the animation build' {
        function Get-MpThreatDetection {}
        Mock Get-MpThreatDetection { @(
                [pscustomobject]@{ Resources = @("file:_$AnimDir\glazewm.exe") },
                [pscustomobject]@{ Resources = @('file:_C:\other\thing.exe') }) }
        @(Get-AnimationQuarantine).Count | Should -Be 1
    }
    It 'finds nothing when Defender is unavailable' {
        function Get-MpThreatDetection {}
        Mock Get-MpThreatDetection { throw 'no Defender' }
        @(Get-AnimationQuarantine).Count | Should -Be 0
    }
    It 'puts the build output back in the official layout' {
        $out = Join-Path $AnimSrc 'target\release'
        New-Item -ItemType Directory -Force $out | Out-Null
        foreach ($f in 'glazewm.exe', 'glazewm-watcher.exe', 'glazewm-cli.exe') { Set-Content (Join-Path $out $f) $f }
        Install-AnimationFiles
        Get-Content (Join-Path $AnimDir 'cli\glazewm.exe') | Should -Be 'glazewm-cli.exe'
        Test-Path (Join-Path $AnimDir 'glazewm-watcher.exe') | Should -BeTrue
    }
    It 'says to build when there is no build output' {
        { Install-AnimationFiles } | Should -Throw '*winarchy animations build*'
    }
    It 'holds animations off on a reinstall until the exclusion is back' {
        Mock Set-Animations {}
        Mock Get-Config { @{ animations = @{ enabled = $true } } }
        Mock Get-AnimationBuild { @{ exe = 'x' } }
        Mock Test-AnimationExclusionNeeded { $true }
        Suspend-AnimationsUntilAllowed
        Should -Invoke Set-Animations -Times 1 -ParameterFilter { $on -eq $false }
    }
    It 'leaves animations alone when off, not built, or already excluded' {
        Mock Set-Animations {}
        Mock Get-Config { @{ animations = @{ enabled = $false } } }
        Mock Get-AnimationBuild { @{ exe = 'x' } }
        Mock Test-AnimationExclusionNeeded { $true }
        Suspend-AnimationsUntilAllowed
        Mock Get-Config { @{ animations = @{ enabled = $true } } }
        Mock Get-AnimationBuild { $null }
        Suspend-AnimationsUntilAllowed
        Mock Get-AnimationBuild { @{ exe = 'x' } }
        Mock Test-AnimationExclusionNeeded { $false }
        Suspend-AnimationsUntilAllowed
        Should -Invoke Set-Animations -Times 0
    }
    It 'never adds the exclusion unattended' {
        function Test-Journaled {}
        Mock Test-DefenderActive { $true }
        Mock Test-Journaled { $false }
        Mock Add-AnimationExclusion {}
        $script:AssumeYes = $true
        try { Request-AnimationExclusion } finally { $script:AssumeYes = $false }
        Should -Invoke Add-AnimationExclusion -Times 0
    }
}

Describe 'Animation build output' {
    It 'tells an installed toolchain from a dated one of the same channel' {
        function rustup { 'nightly-2026-07-20-x86_64-pc-windows-msvc'; 'stable-x86_64-pc-windows-msvc (default)' }
        Test-RustToolchain 'nightly' | Should -BeFalse
        Test-RustToolchain 'nightly-2026-07-20' | Should -BeTrue
        Test-RustToolchain 'stable' | Should -BeTrue
    }
    It 'counts the crates cargo started and names the latest' {
        $s = Get-BuildProgress "warning: missing ``[lints]```n   Compiling serde v1.0.0`n   Compiling wm-common v0.0.0 (C:\x)`n    Finished"
        $s.done | Should -Be 2
        $s.crate | Should -Be 'wm-common'
        (Get-BuildProgress '').done | Should -Be 0
    }
}

Describe 'Animation build toolchains' {
    BeforeAll {
        # Stand-in for git: Invoke-AnimationBuild only looks at its exit code.
        function git { $global:LASTEXITCODE = 0 }
    }
    BeforeEach {
        $AnimSrc = Join-Path $TestDrive 'src'
        $AnimDir = Join-Path $TestDrive 'anim'
        $AnimBuildLog = Join-Path $TestDrive 'logs\glazewm-build.log'
        New-Item -ItemType Directory -Force $AnimDir | Out-Null
        Mock Get-Config { @{ animations = @{ source = @{ repo = 'r/g'; commit = 'd76641418f9642837b63817a8eeed7fbed4aadb5'; version = '3.10.1'; fallbackToolchain = 'nightly-2026-07-20' } } } }
        Mock Test-BuildTools { @() }
        Mock Install-AnimationFiles {}
        $script:calls = [Collections.Generic.List[string]]::new()
        Mock Invoke-BuildTool { $script:calls.Add("update $($arguments[2])"); $true }
        Mock Invoke-CargoBuild { $script:calls.Add("cargo $toolchain"); $true }
    }
    It 'uses an installed nightly as it is (no ~100 MB update every build)' {
        Mock Test-RustToolchain { $true }
        Invoke-AnimationBuild
        $script:calls -join ',' | Should -Be 'cargo nightly'
    }
    It 'installs a missing toolchain first' {
        Mock Test-RustToolchain { $false }
        Invoke-AnimationBuild
        $script:calls -join ',' | Should -Be 'update nightly,cargo nightly'
    }
    It 'updates an installed nightly once when it can''t build, before the fallback' {
        Mock Test-RustToolchain { $true }
        $script:tries = 0
        Mock Invoke-CargoBuild { $script:calls.Add("cargo $toolchain"); (++$script:tries) -gt 1 }
        Invoke-AnimationBuild
        $script:calls -join ',' | Should -Be 'cargo nightly,update nightly,cargo nightly'
    }
    It 'shows the end of the log and fails when no toolchain builds it' {
        Mock Test-RustToolchain { $true }
        Mock Invoke-CargoBuild { $script:calls.Add("cargo $toolchain"); $false }
        Mock Write-Host {}
        { Invoke-AnimationBuild } | Should -Throw '*glazewm-build.log*'
        $script:calls -join ',' | Should -Be 'cargo nightly,update nightly,cargo nightly,cargo nightly-2026-07-20,update nightly-2026-07-20,cargo nightly-2026-07-20'
        Should -Invoke Install-AnimationFiles -Times 0
    }
}

Describe 'Animation setup (install offer)' {
    BeforeAll {
        # From lib/setup.ps1 and lib/targets.ps1, which this file does not load.
        function Write-Step {} ; function Write-Ok {}
        function Add-Unfinished([string]$what) {} ; function Read-YesNo([string]$question, [bool]$default) {}
        function Test-GameHelperCurrent {} ; function Enable-GameHelper {}
    }
    BeforeEach {
        $script:order = [Collections.Generic.List[string]]::new()
        Mock Get-Config { @{ animations = @{ enabled = $false; source = @{ commit = 'abc' } } } }
        Mock Get-AnimationBuild { $null }
        Mock Test-AnimationExclusionNeeded { $true }
        Mock Add-AnimationExclusion { $script:order.Add('exclude') }
        Mock Install-AnimationFiles { $script:order.Add('install') }
        Mock Install-BuildTools { $script:order.Add('tools') }
        Mock Invoke-AnimationBuild { $script:order.Add('build') }
        Mock Get-AnimationPrebuilt { $null }
        Mock Install-AnimationPrebuilt { $script:order.Add('download') }
        Mock Test-GameHelperCurrent { $true }
        Mock Invoke-Animations {}
        Mock Read-YesNo { $true }
    }
    It 'is skipped unattended' {
        $script:AssumeYes = $true
        try { Invoke-AnimationOffer } finally { $script:AssumeYes = $false }
        Should -Invoke Read-YesNo -Times 0
        $script:order.Count | Should -Be 0
    }
    It 'is not offered while animations already run' {
        Mock Get-Config { @{ animations = @{ enabled = $true } } }
        Mock Get-AnimationBuild { @{ exe = 'x' } }
        Invoke-AnimationOffer
        Should -Invoke Read-YesNo -Times 0
    }
    It 'defaults to no for a fresh build and to yes for a restore' {
        Mock Test-AnimationBuildOutput { $false }
        Mock Get-MissingBuildTools { @() }
        Mock Read-YesNo { $false }
        Invoke-AnimationOffer
        Should -Invoke Read-YesNo -ParameterFilter { $default -eq $false }
        Mock Test-AnimationBuildOutput { $true }
        Invoke-AnimationOffer
        Should -Invoke Read-YesNo -ParameterFilter { $default -eq $true }
    }
    It 'restores the build on disk without compiling, exclusion first' {
        Mock Test-AnimationBuildOutput { $true }
        Invoke-AnimationOffer
        $script:order -join ',' | Should -Be 'exclude,install'
        Should -Invoke Invoke-Animations -ParameterFilter { $action -eq 'on' }
    }
    It 'installs tools and builds when nothing is built, exclusion first' {
        Mock Test-AnimationBuildOutput { $false }
        Mock Get-MissingBuildTools { @() }
        Invoke-AnimationOffer
        $script:order -join ',' | Should -Be 'exclude,tools,build'
    }
    It 'downloads the published build instead of compiling, exclusion first' {
        Mock Test-AnimationBuildOutput { $false }
        Mock Get-AnimationPrebuilt { @{ commit = 'abc'; url = 'u'; sha256 = 's' } }
        Invoke-AnimationOffer
        $script:order -join ',' | Should -Be 'exclude,download'
        Should -Invoke Invoke-Animations -ParameterFilter { $action -eq 'on' }
    }
    It 'compiles here when the download fails' {
        Mock Test-AnimationBuildOutput { $false }
        Mock Get-MissingBuildTools { @() }
        Mock Get-AnimationPrebuilt { @{ commit = 'abc'; url = 'u'; sha256 = 's' } }
        Mock Install-AnimationPrebuilt { throw 'the download does not match its pinned SHA-256' }
        Invoke-AnimationOffer
        $script:order -join ',' | Should -Be 'exclude,tools,build'
    }
    It 'leaves an installed build of the pinned commit alone' {
        Mock Test-AnimationBuildOutput { $false }
        Mock Get-AnimationBuild { @{ exe = 'x'; commit = 'abc' } }
        Invoke-AnimationOffer
        $script:order -join ',' | Should -Be 'exclude'
        Should -Invoke Read-YesNo -ParameterFilter { $default -eq $true }
    }
    It 'keeps going when the game helper prompt is declined' {
        Mock Test-AnimationBuildOutput { $true }
        Mock Test-GameHelperCurrent { $false }
        Mock Enable-GameHelper { throw 'declined' }
        Invoke-AnimationOffer
        Should -Invoke Invoke-Animations -ParameterFilter { $action -eq 'on' }
    }
    It 'explains the good and the catch before asking, with the right cost' {
        $fresh = (Get-AnimationPitch $false @('Rust')) -join "`n"
        $fresh | Should -Match 'The good:'
        $fresh | Should -Match 'The catch:'
        $fresh | Should -Match 'installs Rust \(free, a few hundred MB\)'
        $fresh | Should -Match 'Defender'
        (Get-AnimationPitch $false @('Rust', 'Visual C++ build tools')) -join "`n" | Should -Match 'several GB'
        (Get-AnimationPitch $true @()) -join "`n" | Should -Match 'already built on this PC'
        $download = (Get-AnimationPitch $false @() $true) -join "`n"
        $download | Should -Match 'ready-made build'
        $download | Should -Not -Match 'compil'
    }
    It 'reports a failed build as unfinished, not as a crash' {
        Mock Test-AnimationBuildOutput { $false }
        Mock Get-MissingBuildTools { @() }
        Mock Invoke-AnimationBuild { throw 'cargo broke' }
        Mock Add-Unfinished {}
        { Invoke-AnimationOffer } | Should -Not -Throw
        Should -Invoke Add-Unfinished -ParameterFilter { $what -like '*cargo broke*winarchy animations setup*' }
    }
}

Describe 'Wallpaper reveal band' {
    BeforeAll { Add-Type -AssemblyName WindowsBase }
    It 'starts closed and leans like Omarchy''s (slant -0.18)' {
        $pts = Get-RevealBand 1000 500 0
        $pts[0].X | Should -Be $pts[1].X
        $pts[0].X | Should -BeGreaterThan $pts[3].X      # top centre right of bottom centre
    }
    It 'covers the whole surface when done' {
        $pts = Get-RevealBand 1000 500 1
        $pts[0].X | Should -BeLessOrEqual 0
        $pts[1].X | Should -BeGreaterOrEqual 1000
        $pts[3].X | Should -BeLessOrEqual 0
        $pts[2].X | Should -BeGreaterOrEqual 1000
    }
}

Describe 'Status' {
    It 'reports the effective font when none was picked' {
        $Pack = Join-Path $TestDrive 'pack'
        Mock Read-State { @{} }       # not this PC's state.json (its font may be picked)
        Write-Status @{ theme = 't'; background = 'b' }
        (Read-Json (Join-Path $Pack 'status.json')).font | Should -Be 'JetBrainsMono Nerd Font'
    }
}

Describe 'CLI errors' {
    It 'logs FAILED and exits 1' {
        $home2 = Join-Path $TestDrive 'home'
        New-Item -ItemType Directory -Force $home2 | Out-Null
        $cli = Join-Path $root 'bin\winarchy.ps1'
        $saved = $env:USERPROFILE
        try {
            $env:USERPROFILE = $home2
            & (Get-Process -Id $PID).Path -NoProfile -File $cli theme-set no-such-theme *> $null
            $LASTEXITCODE | Should -Be 1
        } finally { $env:USERPROFILE = $saved }
        Get-Content (Join-Path $home2 '.winarchy\logs\winarchy.log') -Raw | Should -Match '\[theme-set\] FAILED: .*no-such-theme'
    }
}

Describe 'GlazeWM starts once' {
    BeforeEach {
        Mock Start-InteractiveProcess {}
        Mock Start-Sleep {}
        Mock Write-Utf8 {}
        $exe = 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe'
    }
    It 'starts none while one holds the mutex, even if the process list misses it' {
        Mock Get-GlazeWmProcess { @() }
        Mock Test-GlazeWmMutex { $true }
        Start-GlazeWM $exe
        Should -Invoke Start-InteractiveProcess -Times 0
    }
    It 'starts one when none runs, and waits for its mutex' {
        Mock Get-GlazeWmProcess { @() }
        Mock Get-Process {}
        Mock Get-NetTCPConnection {}
        $script:checks = 0
        Mock Test-GlazeWmMutex { (++$script:checks) -gt 2 }
        Start-GlazeWM $exe
        Should -Invoke Start-InteractiveProcess -Times 1
        $script:checks | Should -BeGreaterThan 2
    }
    It 'leaves the start to the install when apply runs with -NoRestart' {
        Mock Get-GlazeWmProcess { @() }
        Mock Test-GlazeWmMutex { $false }
        Mock Start-GlazeWM {}
        Switch-GlazeWM @{ glazewm = $exe } -NoRestart
        Should -Invoke Start-GlazeWM -Times 0
    }
    It 'still starts it from a plain apply' {
        Mock Get-GlazeWmProcess { @() }
        Mock Test-GlazeWmMutex { $false }
        Mock Start-GlazeWM {}
        Switch-GlazeWM @{ glazewm = $exe }
        Should -Invoke Start-GlazeWM -Times 1
    }
    It 'knows the mutex in both the CLI and winarchy.ahk' {
        $GlazeWmMutex | Should -Be 'Global\325d0ed7-7f60-4925-8d1b-aa287b26b218'
        Get-Content -Raw (Join-Path $root 'ahk\winarchy.ahk') | Should -Match ([regex]::Escape($GlazeWmMutex))
    }
}
