# Pester tests for the machine-independent logic: run with  Invoke-Pester ./tests
BeforeAll {
    $Verb = 'test'
    $root = Split-Path -Parent $PSScriptRoot
    foreach ($f in 'common', 'detect', 'render', 'themes', 'targets', 'journal', 'apply', 'herdr') { . "$root\lib\$f.ps1" }
    $Code = $root
    # Log lines from tests go to a scratch log, never the real one.
    $LogFile = Join-Path $TestDrive 'winarchy.log'
    # The journal too: the real one in ~/.winarchy/backup is what uninstall replays.
    $BackupRoot = Join-Path $TestDrive 'backup'
}

Describe 'Workspace split' {
    It 'puts five on one monitor' {
        $l = Get-WorkspaceLayout 1 'auto' | Where-Object keepAlive
        $l.Count | Should -Be 5
        ($l | Where-Object monitor -ne 0).Count | Should -Be 0
    }
    It 'splits 5/5 on two monitors' {
        (Get-WorkspaceLayout 2 'auto' | Where-Object keepAlive | Group-Object monitor | ForEach-Object Count) -join ',' | Should -Be '5,5'
    }
    It 'gives three monitors independent slots with unique names' {
        $layout = Get-WorkspaceLayout 3 'auto' | Where-Object keepAlive
        ($layout.name -join ',') | Should -Be (1..15 -join ',')
        foreach ($m in 0..2) {
            (($layout | Where-Object monitor -eq $m).label -join ',') | Should -Be '1,2,3,4,5'
        }
    }
    It 'follows an explicit map and clamps to real monitors' {
        $l = Get-WorkspaceLayout 1 @{ '1' = @('1', '2'); '2' = @('3') }
        ($l | ForEach-Object { "$($_.name)@$($_.monitor)" }) -join ' ' | Should -Be '1@0 2@0 3@0'
    }
    It 'labels the last slot on the second monitor 5' {
        ConvertTo-WorkspacesYaml (Get-WorkspaceLayout 2 'auto') | Should -Match "name: '10'\s+display_name: '5'"
    }
}

Describe 'Workspace monitors' {
    BeforeAll {
        $yaml = "general:`n  x: 1`n`nworkspaces:`n" + (ConvertTo-WorkspacesYaml (Get-WorkspaceLayout 2 'auto')) +
            "`n  - name: 'scratch'`n    display_name: 'S'`n`nwindow_rules:`n  - name: 'not-a-workspace'`n    bind_to_monitor: 7`n"
        function Mon($x, $w, [string[]]$names, [switch]$focus) {
            [pscustomobject]@{ x = $x; y = 0; width = $w; height = 1440; hasFocus = [bool]$focus
                children = @($names | ForEach-Object { [pscustomobject]@{ name = $_; isDisplayed = $false } }) }
        }
    }
    It 'reads the bindings from the workspaces section only' {
        $b = @(Get-WorkspaceBindings $yaml | Where-Object keepAlive)
        ($b | ForEach-Object { "$($_.name)@$($_.monitor)" }) -join ' ' | Should -Be '1@0 2@0 3@0 4@0 5@0 6@1 7@1 8@1 9@1 10@1'
        Get-BoundMonitorCount $yaml | Should -Be 2
        Get-BoundMonitorCount '' | Should -Be 0
    }
    It 'can open two fullscreen windows per monitor without activating empty slots on startup' {
        $bindings = Get-WorkspaceBindings $yaml
        foreach ($m in 0..1) {
            foreach ($slot in 1..2) {
                $space = @($bindings | Where-Object name -eq "fs$m-$slot")
                $space.Count | Should -Be 1
                $space[0].monitor | Should -Be $m
                $space[0].keepAlive | Should -BeFalse
            }
        }
    }
    It 'keeps the split while a monitor sleeps, unless asked to re-split' {
        Get-LayoutMonitorCount 1 2 | Should -Be 2
        Get-LayoutMonitorCount 3 2 | Should -Be 3
        Get-LayoutMonitorCount 1 2 -Resplit | Should -Be 1
        Get-LayoutMonitorCount 0 0 | Should -Be 1
    }
    It 'finds workspaces stranded after a monitor woke up' {
        # 2026-09-25: 6, 9 and 10 stayed on monitor 0 and 8 was not open yet.
        $live = @((Mon 0 3840 '1', '2', '3', '4', '5', '6', '9', '10' -focus), (Mon 3840 2560 '7'))
        $off = @(Get-MisplacedWorkspaces $live (Get-WorkspaceBindings $yaml))
        ($off | ForEach-Object { "$($_.name):$($_.from)>$($_.to)" }) -join ' ' | Should -Be '6:0>1 8:>1 9:0>1 10:0>1'
    }
    It 'leaves workspaces of a sleeping monitor where GlazeWM parked them' {
        $live = @(Mon 0 3840 (1..10 | ForEach-Object { "$_" }))
        @(Get-MisplacedWorkspaces $live (Get-WorkspaceBindings $yaml)).Count | Should -Be 0
    }
    It 'points move-workspace at the target monitor' {
        Get-MonitorDirection (Mon 0 3840 @()) (Mon 3840 2560 @()) | Should -Be 'right'
        Get-MonitorDirection (Mon 3840 2560 @()) (Mon 0 3840 @()) | Should -Be 'left'
        Get-MonitorDirection ([pscustomobject]@{ x = 0; y = 0; width = 100; height = 100 }) ([pscustomobject]@{ x = 0; y = 100; width = 100; height = 100 }) | Should -Be 'down'
    }
}

Describe 'Templates' {
    BeforeAll { $c = @{ background = '#1a1b26'; foreground = '#a9b1d6'; accent = '#7aa2f7'; mode = 'dark'; theme_type = 'dark' } }
    It 'fills plain, _strip and _rgb placeholders' {
        Expand-Template '{{ accent }}|{{ accent_strip }}|{{ accent_rgb }}' $c | Should -Be '#7aa2f7|7aa2f7|122,162,247'
    }
    It 'mixes colors with a percentage or a fraction' {
        Expand-Template '{{ mix background foreground 6% }}' $c | Should -Be '#232431'
        Expand-Template '{{ mix_rgb accent foreground 0.35 }}' $c | Should -Be '138,167,235'
        Expand-Template '{{ mix_strip accent foreground 35 }}' $c | Should -Be '8aa7eb'
    }
    It 'leaves unknown placeholders alone' {
        Expand-Template '{{ nope }}' $c | Should -Be '{{ nope }}'
    }
    It 'Mix ends at both colors' {
        Mix '#000000' '#ffffff' 0 | Should -Be '#000000'
        Mix '#000000' '#ffffff' 1 | Should -Be '#ffffff'
    }
}

Describe 'Flow hotkey conversion' {
    It 'converts <flow> to <ahk>' -TestCases @(
        @{ flow = 'Alt + Space'; ahk = '!{Space}' }
        @{ flow = 'Ctrl + Shift + K'; ahk = '^+k' }
        @{ flow = 'Win + Alt + F1'; ahk = '#!{F1}' }
        @{ flow = $null; ahk = '!{Space}' }
    ) { ConvertTo-AhkHotkey $flow | Should -Be $ahk }
}

Describe 'JSONC edits (VS Code settings keep their comments)' {
    It 'replaces an existing value' {
        $f = Join-Path $TestDrive 'a.json'
        Set-Content $f "{`n  // comment`n  `"workbench.colorTheme`": `"Old`",`n  `"x`": 1`n}"
        Set-JsoncString $f 'workbench.colorTheme' 'New "One"'
        $t = Get-Content -Raw $f
        $t | Should -Match '// comment'
        Get-JsoncString $f 'workbench.colorTheme' | Should -Be 'New "One"'
    }
    It 'adds a missing key' {
        $f = Join-Path $TestDrive 'b.json'
        Set-Content $f "{`n  `"x`": 1`n}"
        Set-JsoncString $f 'workbench.colorTheme' 'Omarchy'
        Get-JsoncString $f 'workbench.colorTheme' | Should -Be 'Omarchy'
        (Get-Content -Raw $f | ConvertFrom-Json).x | Should -Be 1
    }
    It 'adds a key to a file that opens with a comment' {
        $f = Join-Path $TestDrive 'c.json'
        Set-Content $f "// my settings`n`n{`n  `"x`": 1`n}"
        Set-JsoncString $f 'workbench.colorTheme' 'Omarchy'
        Get-JsoncString $f 'workbench.colorTheme' | Should -Be 'Omarchy'
        $t = Get-Content -Raw $f
        $t | Should -Match "^// my settings`r?`n`r?`n\{"
        ($t -replace '(?m)^\s*//.*$') | ConvertFrom-Json | ForEach-Object x | Should -Be 1
    }
    It 'leaves a commented-out copy of the key alone' {
        $f = Join-Path $TestDrive 'd.json'
        Set-Content $f "{`n  // `"workbench.colorTheme`": `"Old`",`n  `"workbench.colorTheme`": `"Live`"`n}"
        Get-JsoncString $f 'workbench.colorTheme' | Should -Be 'Live'
        Set-JsoncString $f 'workbench.colorTheme' 'Omarchy'
        $t = Get-Content -Raw $f
        $t | Should -Match '// "workbench.colorTheme": "Old"'
        $t | Should -Match '  "workbench.colorTheme": "Omarchy"'
    }
    It 'fills an empty file' {
        $f = Join-Path $TestDrive 'e.json'
        Set-Content $f '' -NoNewline
        Set-JsoncString $f 'workbench.colorTheme' 'Omarchy'
        Get-JsoncString $f 'workbench.colorTheme' | Should -Be 'Omarchy'
    }
}

Describe 'Scripts that run elevated' {
    It 'quote a path with an apostrophe (C:\Users\O''Brien)' {
        $path = "C:\Users\O'Brien\AppData\Local\winarchy"
        Invoke-Expression (ConvertTo-PsLiteral $path) | Should -Be $path
        $gh = @{ dir = "C:\ProgramData\it's"; path = '\winarchy\'; name = 'game' }
        $errs = $null
        [void][Management.Automation.Language.Parser]::ParseInput((Get-GameHelperRemoveScript $gh), [ref]$null, [ref]$errs)
        $errs | Should -BeNullOrEmpty
    }
}

Describe 'Write-Json' {
    It 'keeps a 1-item array an array, and an empty one []' {
        $f = Join-Path $TestDrive 'arr.json'
        Write-Json $f @([ordered]@{ a = 1 })
        (Get-Content -Raw $f).Trim() | Should -Match '^\['
        @(Get-Content -Raw $f | ConvertFrom-Json).Count | Should -Be 1
        Write-Json $f @()
        (Get-Content -Raw $f).Trim() | Should -Be '[]'
    }
}

Describe 'Claude Code theme' {
    BeforeEach {
        $script:cdir = Join-Path $TestDrive "claude-$([guid]::NewGuid())"
        New-Item -ItemType Directory $script:cdir | Out-Null
        $env:CLAUDE_CONFIG_DIR = $script:cdir
        $Themes = Join-Path $TestDrive 'themes'
        New-Item -ItemType Directory -Force (Join-Path $Themes '_templates') | Out-Null
        Set-Content (Join-Path $Themes '_templates\claude.json.tpl') '{ "name": "omarchy" }'
    }
    AfterEach { Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue }
    It 'leaves a settings.json that does not parse exactly as it is' {
        $f = Join-Path $script:cdir 'settings.json'
        Set-Content $f '{ "permissions": { "allow": ["Bash"' -NoNewline
        $before = (Get-FileHash $f).Hash
        Set-ClaudeTheme @{} | Should -Be 'skipped'
        (Get-FileHash $f).Hash | Should -Be $before
    }
    It 'sets the theme and keeps the other settings' {
        $f = Join-Path $script:cdir 'settings.json'
        Set-Content $f '{ "permissions": { "allow": ["Bash"] } }'
        Set-ClaudeTheme @{}
        $s = Get-Content -Raw $f | ConvertFrom-Json
        $s.theme | Should -Be 'custom:omarchy'
        $s.permissions.allow | Should -Be 'Bash'
    }
}

Describe 'Theme colour fallbacks' {
    It 'resolves a theme with only the basic colours exactly as Omarchy''s omarchy-theme-color does' {
        # omarchy-theme-color.tsv: `omarchy-theme-color --file colors.toml --all` from Omarchy (quattro).
        $Themes = Join-Path $root 'tests\fixtures'
        $c = Read-Colors 'theme-min'
        foreach ($line in Get-Content (Join-Path $Themes 'theme-min\omarchy-theme-color.tsv')) {
            $k, $v = $line -split "`t", 2
            "$k=$($c[$k])" | Should -Be "$k=$v"
        }
    }
    It 'reads single-quoted values and the legacy theme_type' {
        $Themes = Join-Path $TestDrive 'themes'
        New-Item -ItemType Directory -Force "$Themes\t" | Out-Null
        Set-Content "$Themes\t\colors.toml" "theme_type = 'light'`nbackground = '#fafafa'`nforeground = `"#111111`" # ink"
        $c = Read-Colors 't'
        $c.mode | Should -Be 'light'
        $c.foreground | Should -Be '#111111'
        $c.red | Should -BeNullOrEmpty
    }
    It 'takes GlazeWM''s focused border from Hyprland''s active border when the theme has one' {
        $Themes = Join-Path $TestDrive 'themes'
        New-Item -ItemType Directory -Force "$Themes\b" | Out-Null
        Set-Content "$Themes\b\colors.toml" "accent = `"#7aa2f7`"`nhyprland_active_border = `"rgba(26A269ee) rgba(2ec27eee) 45deg`""
        (Read-Colors 'b').focused_border | Should -Be '#26a269'
    }
}

Describe 'Backup journal' {
    BeforeEach {
        $script:JournalDir = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:JournalDir | Out-Null
        Set-Content (Join-Path $script:JournalDir 'journal.json') '{"entries":[]}'
        $script:JournalCache = $null
    }
    It 'records the first original only' {
        $f = Join-Path $TestDrive 'settings.json'
        Set-Content $f '{"a":1}'
        Save-File $f
        Set-Content $f '{"a":2}'
        Save-File $f
        (Read-Journal).entries.Count | Should -Be 1
    }
    It 'restores a JSON property and removes one that did not exist' {
        $f = Join-Path $TestDrive 'wt.json'
        Set-Content $f '{"profiles":{"defaults":{"padding":"8"}}}'
        Save-JsonProperty $f 'profiles.defaults.padding'
        Save-JsonProperty $f 'profiles.defaults.colorScheme'
        Set-Content $f '{"profiles":{"defaults":{"padding":"14","colorScheme":"Omarchy"}}}'
        foreach ($e in (Read-Journal).entries) { Restore-JournalEntry $e $script:JournalDir }
        $o = Get-Content -Raw $f | ConvertFrom-Json
        $o.profiles.defaults.padding | Should -Be '8'
        $o.profiles.defaults.PSObject.Properties.Name | Should -Not -Contain 'colorScheme'
    }
    It 'restores a file that did not exist by deleting it' {
        $f = Join-Path $TestDrive 'new.txt'
        Save-File $f
        Set-Content $f 'x'
        foreach ($e in (Read-Journal).entries) { Restore-JournalEntry $e $script:JournalDir }
        Test-Path $f | Should -BeFalse
    }
}

Describe 'Uninstall keeps what changed since install' {
    BeforeEach {
        $script:JournalDir = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:JournalDir | Out-Null
        Set-Content (Join-Path $script:JournalDir 'journal.json') '{"entries":[]}'
        $script:JournalCache = $null
        $script:home_ = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:home_ | Out-Null
        function Undo { foreach ($e in (Read-Journal).entries) { Restore-JournalEntry $e $script:JournalDir } }
        Mock Log {}
    }
    It 'takes only the Herdr block out of the PowerShell profile' {
        $f = Join-Path $script:home_ 'profile.ps1'
        Set-Content $f 'Set-Alias ll ls'
        Save-File $f
        [void](Set-HerdrProfile $f)
        Add-Content $f 'Set-Alias later gci'
        Undo
        $t = Get-Content -Raw $f
        $t | Should -Match 'Set-Alias ll ls'
        $t | Should -Match 'Set-Alias later gci'
        $t | Should -Not -Match ([regex]::Escape($HerdrProfileBegin))
    }
    It 'deletes a profile that only ever held the Herdr block' {
        $f = Join-Path $script:home_ 'profile.ps1'
        Save-File $f
        [void](Set-HerdrProfile $f)
        Undo
        Test-Path $f | Should -BeFalse
    }
    It 'takes only the Omarchy theme out of VS Code extensions.json' {
        $f = Join-Path $script:home_ '.vscode\extensions\extensions.json'
        New-Item -ItemType Directory (Split-Path $f) | Out-Null
        Set-Content $f '[]'
        Save-File $f
        Set-Content $f '[{"identifier":{"id":"local.omarchy-theme"}},{"identifier":{"id":"later.ext"}}]'
        Undo
        $ids = @((Get-Content -Raw $f | ConvertFrom-Json) | ForEach-Object { $_.identifier.id })
        $ids | Should -Be @('later.ext')
    }
    It 'puts back only the Flow Launcher settings winarchy set' {
        $f = Join-Path $script:home_ 'FlowLauncher\Settings\Settings.json'
        New-Item -ItemType Directory (Split-Path $f) | Out-Null
        Set-Content $f '{"Theme":"Win11Light","Hotkey":"Alt + Space"}'
        Save-File $f
        Set-Content $f '{"Theme":"Omarchy","UseSound":false,"Hotkey":"Ctrl + Space"}'
        Undo
        $s = Get-Content -Raw $f | ConvertFrom-Json
        $s.Theme | Should -Be 'Win11Light'
        $s.Hotkey | Should -Be 'Ctrl + Space'
        $s.PSObject.Properties.Name | Should -Not -Contain 'UseSound'
    }
    It 'puts back only the btop theme lines' {
        $f = Join-Path $script:home_ 'btop.conf'
        Set-Content $f "color_theme = `"Default`"`ntheme_background = True`nupdate_ms = 2000"
        Save-File $f
        Set-Content $f "color_theme = `"omarchy`"`ntheme_background = False`nupdate_ms = 500"
        Undo
        $t = Get-Content -Raw $f
        $t | Should -Match 'color_theme = "Default"'
        $t | Should -Match 'theme_background = True'
        $t | Should -Match 'update_ms = 500'
    }
    It 'takes out only the Run values of apps winarchy set up' {
        $vals = @{ Steam = 'steam.exe'; Discord = 'C:\Discord\Update.exe'; 'Flow.Launcher' = 'C:\Users\x\AppData\Local\FlowLauncher\Flow.Launcher.exe' }
        Mock Get-ItemProperty { [pscustomobject]$vals } -ParameterFilter { $Path -like '*CurrentVersion\Run' }
        Mock Remove-ItemProperty {}
        Mock Write-Host {}
        Restore-JournalEntry @{ kind = 'runkeys'; names = @('Steam') } $script:JournalDir
        Should -Invoke Remove-ItemProperty -Times 1 -Exactly
        Should -Invoke Remove-ItemProperty -ParameterFilter { $Name -eq 'Flow.Launcher' } -Times 1
    }
}

Describe 'Minimize animation (blockMinimize)' {
    BeforeEach {
        $script:JournalDir = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:JournalDir | Out-Null
        Set-Content (Join-Path $script:JournalDir 'journal.json') '{"entries":[]}'
        $script:JournalCache = $null
        $script:anim = 1
        Mock Get-MinimizeAnimation { $script:anim }
        Mock Set-MinimizeAnimation { $script:anim = $on }
        Mock Log {}
    }
    It 'turns it off, and uninstall puts the original back' {
        Set-MinimizeAnimationPolicy @{ blockMinimize = $true }
        $script:anim | Should -Be 0
        foreach ($e in (Read-Journal).entries) { Restore-JournalEntry $e $script:JournalDir }
        $script:anim | Should -Be 1
    }
    It 'puts the original back when blockMinimize is turned off' {
        Set-MinimizeAnimationPolicy @{ blockMinimize = $true }
        Set-MinimizeAnimationPolicy @{ blockMinimize = $false }
        $script:anim | Should -Be 1
    }
    It 'leaves an animation that was already off alone, and records nothing' {
        $script:anim = 0
        Set-MinimizeAnimationPolicy @{ blockMinimize = $true }
        Set-MinimizeAnimationPolicy @{ blockMinimize = $false }
        $script:anim | Should -Be 0
        (Read-Journal).entries.Count | Should -Be 0
    }
}

Describe 'Windows Snap (disableSnap)' {
    BeforeEach {
        $script:JournalDir = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:JournalDir | Out-Null
        Set-Content (Join-Path $script:JournalDir 'journal.json') '{"entries":[]}'
        $script:JournalCache = $null
        $script:snap = @{ arrange = '1'; bar = $null; flyout = $null }
        $script:snapSets = 0
        Mock Get-SnapState { $script:snap.Clone() }
        Mock Set-SnapState { $script:snap = @{ arrange = $s.arrange; bar = $s.bar; flyout = $s.flyout }; $script:snapSets++ }
        Mock Log {}
    }
    It 'turns it off, and uninstall puts the original back' {
        Set-SnapPolicy @{}
        Test-SnapOff $script:snap | Should -BeTrue
        foreach ($e in (Read-Journal).entries) { Restore-JournalEntry $e $script:JournalDir }
        $script:snap.arrange | Should -Be '1'
        $script:snap.bar | Should -BeNullOrEmpty
        $script:snap.flyout | Should -BeNullOrEmpty
    }
    It 'puts the original back when disableSnap is turned off' {
        Set-SnapPolicy @{ disableSnap = $true }
        Set-SnapPolicy @{ disableSnap = $false }
        $script:snap.arrange | Should -Be '1'
    }
    It 'leaves Snap that was already off alone, and records nothing' {
        $script:snap = @{ arrange = '0'; bar = 0; flyout = 0 }
        Set-SnapPolicy @{ disableSnap = $true }
        Set-SnapPolicy @{ disableSnap = $false }
        $script:snapSets | Should -Be 0
        (Read-Journal).entries.Count | Should -Be 0
    }
}

Describe 'Bar restart' {
    # Zebar attaches to its parent's console: from `winarchy update` it would log into
    # that terminal and die with it. It must be started through (console-less) AutoHotkey.
    BeforeAll {
        # All of Stop-Zebar: with only Get-Process stubbed, the webview half of it found the
        # real Zebar's WebView2 processes and stopped them, leaving the bar empty.
        Mock Get-Process {}
        Mock Get-CimInstance {}
        Mock Get-NetTCPConnection {}
        Mock Stop-Process {}
        Mock Set-ZebarStartup {}
        Mock Start-Sleep {}
        Mock Start-Process {}
        Mock Start-Hidden {}
    }
    It 'starts Zebar through AutoHotkey, not from this console' {
        Restart-Bar @{ zebar = 'C:\z\zebar.exe'; ahk = 'C:\a\AutoHotkey64.exe' }
        Should -Invoke Start-Process -Times 1 -ParameterFilter { $FilePath -eq 'C:\a\AutoHotkey64.exe' -and $ArgumentList -contains 'bar-start' }
        Should -Invoke Start-Hidden -Times 0
    }
    It 'falls back to a direct start without AutoHotkey' {
        Restart-Bar @{ zebar = 'C:\z\zebar.exe' }
        Should -Invoke Start-Hidden -Times 1
    }
    It 'waits until the old Zebar lets go of its page server''s port' {
        # Started while it is held, Zebar runs with no page server: "refused to connect".
        $script:looks = 0
        Mock Get-NetTCPConnection { $script:looks++; if ($script:looks -lt 3) { 'listening' } }
        Restart-Bar @{ zebar = 'C:\z\zebar.exe' }
        Should -Invoke Get-NetTCPConnection -Times 3 -Exactly -ParameterFilter { $LocalPort -eq 6124 }
        Should -Invoke Start-Hidden -Times 1
    }
}

Describe 'The bar stays up (winarchy.ahk)' {
    BeforeAll {
        $ahk = Get-Content -Raw "$root\ahk\winarchy.ahk"
        function Get-AhkFunction([string]$name) {
            if ($ahk -match "(?ms)^$name\([^)]*\)\s*\{.*?^\}") { $Matches[0] } else { throw "no $name in winarchy.ahk" }
        }
    }
    It 'restarts Zebar when its page is gone, not just when zebar.exe is' {
        Get-AhkFunction 'BarGuard' | Should -Match 'ZebarPageAlive\(\)'
        Get-AhkFunction 'BarGuard' | Should -Match 'RestartZebar\('
        Get-AhkFunction 'ZebarPageAlive' | Should -Match 'msedgewebview2\.exe'
        Get-AhkFunction 'ZebarPageAlive' | Should -Match '--type=renderer'
    }
    It 'is not held back by Windows'' own busy state, only by what covers it' {
        Get-AhkFunction 'BarGuard' | Should -Match 'BarHeldBack\(\)'
        Get-AhkFunction 'BarGuard' | Should -Not -Match 'Busy\(\)'
        Get-AhkFunction 'RestartBar' | Should -Not -Match 'Busy\(\)'
        Get-AhkFunction 'BarHeldBack' | Should -Not -Match 'FullscreenState\(\)'
    }
    It 'hides only for real fullscreen windows' {
        Get-AhkFunction 'CoveredMonitors' | Should -Match 'CoversBar\('
        Get-AhkFunction 'CoveredMonitors' | Should -Not -Match 'IsFullscreenWindow\('
        $c = Get-AhkFunction 'CoversBar'
        $c | Should -Match 'IsCloaked'
        $c | Should -Match '0x40000'          # maximized with its frame: full width, not fullscreen
        $c | Should -Match '0x08000080'       # tool / no-activate windows (the wallpaper reveal)
    }
    It 'leaves a display change to Zebar instead of closing the bars' {
        Get-AhkFunction 'OnDisplayChange' | Should -Not -Match 'RestartBar\(|CloseBar\('
        Get-AhkFunction 'BarGuard' | Should -Match 'BarLayoutOk\(\)'
    }
    It 'keeps the bars at winarchy.ini''s height after a text size change' {
        Get-AhkFunction 'BarGuard' | Should -Match 'RefreshEnv\(\)'
        Get-AhkFunction 'BarGuard' | Should -Match 'FixBarHeights\(\)'
    }
    It 'restarts a Zebar running without its page server, and waits for the old one''s port' {
        Get-AhkFunction 'BarGuard' | Should -Match 'ZebarServerUp\(\)'
        Get-AhkFunction 'RestartZebar' | Should -Match 'ZebarServerUp\(\)'
        Get-AhkFunction 'ZebarServerUp' | Should -Match 'GetExtendedTcpTable'
        $ahk | Should -Match 'ZebarPort := 6124'
        $ZebarPort | Should -Be 6124          # lib/apply.ps1: the two must agree
    }
}

Describe 'Theme palette' {
    # theme.css (bar + menu) and index.json (the theme picker's live preview) must use the
    # same color names, or a previewed theme would morph only halfway.
    BeforeAll { Mock Log {} }
    BeforeEach {
        $Themes = Join-Path $TestDrive ([guid]::NewGuid())
        $Pack = Join-Path $TestDrive ([guid]::NewGuid())
        $Thumbs = Join-Path $Pack 'thumbs'
        $Walls = Join-Path $TestDrive 'no-walls'
        # 8-digit hex and missing keys, like some Omarchy themes.
        New-Item -ItemType Directory -Force "$Themes\test-theme" | Out-Null
        Set-Content "$Themes\test-theme\colors.toml" "background = `"#101010ff`"`nforeground = `"#e0e0e0`"`naccent = `"#ff8800`"`nhyprland_active_border = `"rgba(26a269ee)`""
        Set-Content "$Themes\test-theme\preview.png" 'png'
    }
    It 'writes every palette color into theme.css as #rrggbb' {
        $palette = Get-BarPalette (Read-Colors 'test-theme')
        $palette.Values | ForEach-Object { $_ | Should -Match '^#[0-9a-fA-F]{6}$' }
        $palette['bg'] | Should -Be '#101010'
        $palette['bg-light'] | Should -Not -BeNullOrEmpty
        Set-BarTheme (Read-Colors 'test-theme')
        $written = [regex]::Matches((Get-Content -Raw "$Pack\theme.css"), '--([\w-]+):') | ForEach-Object { $_.Groups[1].Value }
        $written | Should -Be @($palette.Keys)
    }
    It 'follows into your own Zebar packs that carry a copy of theme.css, and no others' {
        $mine = Join-Path (Split-Path $Pack) "mine-$([guid]::NewGuid())"
        $own = Join-Path (Split-Path $Pack) "own-$([guid]::NewGuid())"
        $bare = Join-Path (Split-Path $Pack) "bare-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Force $mine, $own, $bare | Out-Null
        foreach ($d in $mine, $own, $bare) { Set-Content "$d\zpack.json" '{}' }
        Set-Content "$mine\theme.css" "/* Generated by winarchy theme-set. */`n:root { --bg: #000000; }"
        Set-Content "$own\theme.css" ':root { --bg: hotpink; }'
        Set-BarTheme (Read-Colors 'test-theme')
        Get-Content -Raw "$mine\theme.css" | Should -Be (Get-Content -Raw "$Pack\theme.css")
        Get-Content -Raw "$own\theme.css" | Should -Match 'hotpink'
        Test-Path "$bare\theme.css" | Should -BeFalse
    }
    It 'only animates colors that theme.css defines' {
        $keys = @((Get-BarPalette (Read-Colors 'test-theme')).Keys)
        foreach ($css in 'menu.css', 'bar.css') {
            $registered = [regex]::Matches((Get-Content -Raw "$Code\zebar\omarchy\$css"), '@property --([\w-]+)') | ForEach-Object { $_.Groups[1].Value }
            $registered | Should -Not -BeNullOrEmpty
            $registered | ForEach-Object { $keys | Should -Contain $_ }
        }
    }
    It 'indexes each theme with its palette and a 960px preview' {
        Mock New-Thumb {}
        Mock Write-Status {}
        Mock Get-BackgroundDirs { @() }
        Update-Index
        $t = (Get-Content -Raw "$Pack\index.json" | ConvertFrom-Json).themes[0]
        $t.palette.accent | Should -Be '#ff8800'
        $t.thumb | Should -Be 'thumbs/_themes-960/test-theme.jpg'
        Should -Invoke New-Thumb -Times 1 -ParameterFilter { $Width -eq 960 }
    }
}

Describe 'Background landing' {
    BeforeAll { . "$Code\lib\transition.ps1" }
    It 'finds the monitor the picker covers, left of the primary too' {
        Test-OnMonitor @(1920, 1080) @(0, 0, 3840, 2160) | Should -BeTrue
        Test-OnMonitor @(-960, 540) @(-1920, 0, 1920, 1080) | Should -BeTrue
        Test-OnMonitor @(3840, 10) @(0, 0, 3840, 2160) | Should -BeFalse
        Test-OnMonitor $null @(0, 0, 3840, 2160) | Should -BeFalse
    }
    It 'names the new background in status.json only once the desktop has it' {
        $Pack = Join-Path $TestDrive ([guid]::NewGuid())
        $wall = Join-Path $TestDrive 'wall.jpg'
        Set-Content $wall 'jpg'
        Mock Save-Wallpaper {}; Mock Save-LockScreen {}; Mock Save-State {}; Mock Start-Hidden {}; Mock Log {}
        Mock Get-Paths { @{ powershell = 'powershell.exe' } }
        Mock Set-DesktopWallpaper {
            $script:seen = (Read-Json (Join-Path $Pack 'status.json'))?.background; $script:cov = $covered
            & $after                                   # the wallpaper is set (reveal still playing)
            $script:set = (Read-Json (Join-Path $Pack 'status.json'))?.background
        }
        Set-Background $wall @{ theme = 't'; background = 'old'; perTheme = @{} } @(10, 20)
        $script:seen | Should -Not -Be $wall
        $script:set | Should -Be $wall
        $script:cov | Should -Be @(10, 20)
        (Read-Json (Join-Path $Pack 'status.json')).background | Should -Be $wall
    }
    It 'plays the same band as the desktop reveal' {
        $js = Get-Content -Raw "$Code\zebar\omarchy\menu.js"
        $ps = Get-Content -Raw "$Code\lib\transition.ps1"
        [regex]::Match($js, 'const LAND_MS = (\d+)').Groups[1].Value | Should -Be ([regex]::Match($ps, '\$ms / (\d+)\.0').Groups[1].Value)
        $js | Should -Match '0\.09 \* h'                  # half of Omarchy's 0.18 slant
        $ps | Should -Match '0\.18 \* \$h / 2'
    }
}
Describe 'Browser color task' {
    BeforeEach {
        $script:BrowserTaskInfo = $null
        # Task Scheduler COM stand-in: only the folders listed have the task.
        function New-FakeScheduler([string[]]$has) {
            $svc = [pscustomobject]@{ has = $has }
            $svc | Add-Member ScriptMethod Connect {}
            $svc | Add-Member ScriptMethod GetFolder {
                param($p)
                $f = [pscustomobject]@{ p = $p; ok = $this.has -contains $p }
                $f | Add-Member ScriptMethod GetTask { param($n) if (-not $this.ok) { throw 'not found' }; [pscustomobject]@{ Path = "$($this.p)\$n" } }
                $f
            }
            $svc
        }
    }
    It 'finds the task set up under the old name, and its folder' {
        Mock New-Object { New-FakeScheduler '\omarchy-win' } -ParameterFilter { $ComObject -eq 'Schedule.Service' }
        $t = Get-BrowserTask
        $t.path | Should -Be '\omarchy-win\'
        $t.dir | Should -Be (Join-Path $env:ProgramData 'omarchy-win')
        $t.task.Path | Should -Be '\omarchy-win\browser-color'
        Test-BrowserTask | Should -BeTrue
    }
    It 'prefers the winarchy task and asks the scheduler only once' {
        Mock New-Object { New-FakeScheduler '\winarchy', '\omarchy-win' } -ParameterFilter { $ComObject -eq 'Schedule.Service' }
        (Get-BrowserTask).path | Should -Be '\winarchy\'
        [void](Get-BrowserTask)
        Should -Invoke New-Object -Times 1 -Exactly
    }
    It 'reports no task, with the default folder for browser-setup' {
        Mock New-Object { New-FakeScheduler @() } -ParameterFilter { $ComObject -eq 'Schedule.Service' }
        Test-BrowserTask | Should -BeFalse
        (Get-BrowserTask).dir | Should -Be (Join-Path $env:ProgramData 'winarchy')
    }
}

Describe 'AutoHotkey settings ini' {
    BeforeAll {
        function BaseCfg($over) {
            Merge-Hashtable @{
                apps = @{ editor = 'notepad.exe'; terminal = 'auto'; browser = 'auto'; files = 'explorer.exe' }
                takeOverWinSpace = $true; launchers = $true; hideTaskbar = $true; gap = 10; barHeight = 26
                syncAtLogin = $true; screensaver = @{ enabled = $false; idleSeconds = 150 }; weather = $true
                gameMode = $true; games = @(); gameDirs = @(); blockMinimize = $true; minimizeAllowed = @()
            } $over
        }
        function IniText { Get-Content -Raw (Join-Path $Generated 'winarchy.ini') }
    }
    It 'writes gameDirs, blockMinimize and minimizeAllowed' {
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{} (BaseCfg @{ games = @('Foo', 'Bar.exe'); gameDirs = @('C:\Games', '', 'G:\'); minimizeAllowed = @('Spotify') })
        IniText | Should -Match 'games=Foo\|Bar'
        IniText | Should -Match 'gameDirs=C:\\Games\|G:\\'
        IniText | Should -Match 'blockMinimize=1'
        IniText | Should -Match 'minimizeAllowed=Spotify'
    }
    It 'defaults gameFocusGuard on, and turns it off' {
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{} (BaseCfg @{})
        IniText | Should -Match 'gameFocusGuard=1'
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{} (BaseCfg @{ gameFocusGuard = $false })
        IniText | Should -Match 'gameFocusGuard=0'
    }
    It 'turns blockMinimize off' {
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{} (BaseCfg @{ blockMinimize = $false })
        IniText | Should -Match 'blockMinimize=0'
    }
    It 'defaults openOnHoveredMonitor on, and turns it off' {
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{} (BaseCfg @{})
        IniText | Should -Match 'openOnHoveredMonitor=1'
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{} (BaseCfg @{ openOnHoveredMonitor = $false })
        IniText | Should -Match 'openOnHoveredMonitor=0'
    }
    It 'takes the private-window switch from apps.browser when it overrides the default' {
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{ browser = 'C:\c\chrome.exe'; browserPrivate = '--incognito' } (BaseCfg @{ apps = @{ browser = 'C:\ff\firefox.exe' } })
        IniText | Should -Match 'browser=C:\\ff\\firefox\.exe'
        IniText | Should -Match 'browserPrivate=-private-window'
        $Generated = Join-Path $TestDrive ([guid]::NewGuid())
        Write-AhkIni @{ browser = 'C:\e\msedge.exe'; browserPrivate = '--inprivate' } (BaseCfg @{})
        IniText | Should -Match 'browserPrivate=--inprivate'
    }
}

Describe 'User paths' {
    BeforeAll { $script:realProfile = $env:USERPROFILE }
    AfterEach { $env:USERPROFILE = $script:realProfile }
    It 'finds ~\Pictures where Windows keeps it (OneDrive moves it)' {
        $env:USERPROFILE = Join-Path $TestDrive 'profile-empty'
        Mock Get-KnownUserFolder { 'D:\OneDrive\Pictures' } -ParameterFilter { $name -eq 'Pictures' }
        Expand-UserPath '~\Pictures\Wallpapers' | Should -Be 'D:\OneDrive\Pictures\Wallpapers'
    }
    It 'asks Windows for the real folder' {
        $env:USERPROFILE = $script:realProfile
        Get-KnownUserFolder 'Pictures' | Should -Be ([Environment]::GetFolderPath('MyPictures'))
    }
    It 'keeps a literal folder that exists' {
        $env:USERPROFILE = Join-Path $TestDrive 'profile-full'
        New-Item -ItemType Directory -Force "$env:USERPROFILE\Pictures\Wallpapers" | Out-Null
        Expand-UserPath '~\Pictures\Wallpapers' | Should -Be "$env:USERPROFILE\Pictures\Wallpapers"
    }
    It 'leaves other ~ paths alone' {
        $env:USERPROFILE = Join-Path $TestDrive 'profile-empty'
        Expand-UserPath '~\Art' | Should -Be "$env:USERPROFILE\Art"
    }
}

Describe 'Omarchy apps'' theme file' {
    BeforeAll { $script:realProfile = $env:USERPROFILE; $script:realXdg = $env:XDG_STATE_HOME }
    AfterEach { $env:USERPROFILE = $script:realProfile; $env:XDG_STATE_HOME = $script:realXdg }
    It 'puts the theme''s colors.toml where Omawrite, Omacalc, Omacut and Hype read it, journalled' {
        $env:USERPROFILE = Join-Path $TestDrive 'profile'
        $env:XDG_STATE_HOME = Join-Path $TestDrive 'xdg'
        $Themes = Join-Path $TestDrive 'themes'
        New-Item -ItemType Directory -Force (Join-Path $Themes 'nord') | Out-Null
        Set-Content (Join-Path $Themes 'nord\colors.toml') 'accent = "#88c0d0"'
        Mock Save-File {}
        Set-OmarchyStateTheme 'nord'
        Get-Content -Raw "$env:USERPROFILE\.local\state\omarchy\current\theme\colors.toml" | Should -Match '88c0d0'
        Get-Content -Raw "$env:XDG_STATE_HOME\omarchy\current\theme\colors.toml" | Should -Match '88c0d0'
        Should -Invoke Save-File -Times 2
    }
    It 'writes nothing for a theme without colors' {
        $env:USERPROFILE = Join-Path $TestDrive 'profile2'
        $Themes = Join-Path $TestDrive 'nothemes'
        Set-OmarchyStateTheme 'missing'
        Test-Path "$env:USERPROFILE\.local" | Should -BeFalse
    }
}

Describe 'OneDrive placeholders' {
    It 'leaves out pictures that are only in the cloud, and counts them' {
        $d = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory -Force $d | Out-Null
        Set-Content (Join-Path $d 'here.jpg') 'x'; Set-Content (Join-Path $d 'cloud.jpg') 'x'; Set-Content (Join-Path $d 'notes.txt') 'x'
        $cloud = Get-Item (Join-Path $d 'cloud.jpg')
        $cloud.Attributes = $cloud.Attributes -bor [IO.FileAttributes]::Offline
        $script:CloudSkipped = @{}
        try { @(Get-LocalImages $d).Name | Should -Be @('here.jpg') } finally { $skipped = $script:CloudSkipped; $script:CloudSkipped = $null }
        $skipped[$d] | Should -Be 1
    }
}

Describe 'Bundled theme' {
    It 'ships a complete Omarchy colors.toml' {
        $c = Get-Content -Raw (Join-Path $root 'default\themes\tokyo-night\colors.toml')
        foreach ($k in 'mode', 'accent', 'background', 'foreground', 'red', 'bright_magenta', 'selection') { $c | Should -Match "(?m)^$k = " }
    }
    It 'fills an empty themes folder, and never replaces a downloaded copy' {
        $Themes = Join-Path $TestDrive ([guid]::NewGuid())
        Mock Log {}
        Add-BundledThemes
        Test-Path (Join-Path $Themes 'tokyo-night\colors.toml') | Should -BeTrue
        Set-Content (Join-Path $Themes 'tokyo-night\colors.toml') 'downloaded'
        Add-BundledThemes
        Get-Content (Join-Path $Themes 'tokyo-night\colors.toml') | Should -Be 'downloaded'
    }
}

Describe 'Zebar startup' {
    It 'opens winarchy''s bar when Zebar has no settings yet' {
        $c = @(Get-ZebarStartupConfigs $null)
        $c.Count | Should -Be 1
        $c[0].pack | Should -Be 'omarchy'
        $c[0].widget | Should -Be 'bar'
    }
    It 'replaces the starter bar Zebar''s first run writes' {
        $cur = '{"startupConfigs":[{"pack":"glzr-io.starter","widget":"with-glazewm","preset":"default"}]}' | ConvertFrom-Json
        $c = Get-ZebarStartupConfigs $cur
        @($c | ForEach-Object { "$($_.pack)/$($_.widget)" }) -join ',' | Should -Be 'omarchy/bar'
    }
    It 'drops the starter bar next to winarchy''s, and keeps your own widgets' {
        $cur = '{"startupConfigs":[{"pack":"mine","widget":"clock","preset":"p"},{"pack":"glzr-io.starter","widget":"vanilla","preset":"default"},{"pack":"omarchy","widget":"bar","preset":"default"}]}' | ConvertFrom-Json
        @(Get-ZebarStartupConfigs $cur | ForEach-Object { "$($_.pack)/$($_.widget)" }) -join ',' | Should -Be 'omarchy/bar,mine/clock'
    }
    It 'leaves settings that already open winarchy''s bar alone' {
        $cur = '{"startupConfigs":[{"pack":"omarchy","widget":"bar","preset":"default"},{"pack":"mine","widget":"clock","preset":"p"}]}' | ConvertFrom-Json
        Get-ZebarStartupConfigs $cur | Should -BeNullOrEmpty
    }
    It 'writes the file once, journaled first' {
        $ZebarSettings = Join-Path $TestDrive 'zebar\settings.json'
        New-Item -ItemType Directory -Force (Split-Path $ZebarSettings) | Out-Null
        Set-Content $ZebarSettings '{"startupConfigs":[{"pack":"glzr-io.starter","widget":"with-glazewm","preset":"default"}]}'
        Mock Save-File {}
        Set-ZebarStartup
        Set-ZebarStartup
        Should -Invoke Save-File -Times 1
        $s = Get-Content -Raw $ZebarSettings | ConvertFrom-Json
        @($s.startupConfigs).Count | Should -Be 1
        $s.startupConfigs[0].pack | Should -Be 'omarchy'
    }
}

Describe 'Sync' {
    BeforeEach {
        Mock Save-OmarchyFiles {}
        Mock Add-BundledThemes {}
        Mock Initialize-Branding {}
        Mock Update-Index {}
        $Themes = Join-Path $TestDrive 'themes'; $Walls = Join-Path $TestDrive 'walls'; $Thumbs = Join-Path $TestDrive 'thumbs'
    }
    It 'downloads, then rebuilds the pickers' {
        Invoke-Sync
        Should -Invoke Save-OmarchyFiles -Times 1
        Should -Invoke Update-Index -Times 1
    }
    It 'only rebuilds the pickers offline' {
        Invoke-Sync -Offline
        Should -Invoke Save-OmarchyFiles -Times 0
        Should -Invoke Update-Index -Times 1
    }
}

Describe 'Zebar client download' {
    It 'saves the esm.sh bundle as it is' {
        $d = Join-Path $TestDrive ([guid]::NewGuid()); New-Item -ItemType Directory $d | Out-Null
        Save-ZebarClient '3.0.3' $d { param($u) 'export{a as createProvider};' }
        Get-Content -Raw "$d\zebar.mjs" | Should -Match 'createProvider'
        @(Get-ChildItem $d -Filter 'zebar-dep-*').Count | Should -Be 0
    }
    It 'falls back to jsDelivr and points every import at a local copy' {
        $d = Join-Path $TestDrive ([guid]::NewGuid()); New-Item -ItemType Directory $d | Out-Null
        $site = @{
            'https://cdn.jsdelivr.net/npm/zebar@3.0.3/+esm' = 'import{z}from"/npm/zod@3.24.2/+esm";import{invoke}from"/npm/@tauri-apps/api@2.0.2/core/+esm";export{L as createProvider};'
            'https://cdn.jsdelivr.net/npm/zod@3.24.2/+esm' = 'export const z=1;'
            'https://cdn.jsdelivr.net/npm/@tauri-apps/api@2.0.2/core/+esm' = 'import"/npm/zod@3.24.2/+esm";export const invoke=1;'
        }
        Save-ZebarClient '3.0.3' $d { param($u) if ($u -like '*esm.sh*') { throw 'blocked' }; $site[$u] ?? (throw "404 $u") }
        $main = Get-Content -Raw "$d\zebar.mjs"
        $main | Should -Match '"\./zebar-dep-zod_3\.24\.2\.mjs"'
        $main | Should -Match '"\./zebar-dep-_tauri-apps_api_2\.0\.2_core\.mjs"'
        Get-Content -Raw "$d\zebar-dep-_tauri-apps_api_2.0.2_core.mjs" | Should -Match '"\./zebar-dep-zod_3\.24\.2\.mjs"'
        (Get-ChildItem $d -Filter *.mjs | Get-Content -Raw) -join '' | Should -Not -Match '"/npm/'
    }
    It 'writes nothing, and throws for apply to log, when neither site answers' {
        $d = Join-Path $TestDrive ([guid]::NewGuid()); New-Item -ItemType Directory $d | Out-Null
        { Save-ZebarClient '3.0.3' $d { param($u) throw 'offline' } } | Should -Throw
        @(Get-ChildItem $d).Count | Should -Be 0
    }
    It 'never lets a failed download stop apply' {
        $src = Get-Content -Raw (Join-Path $root 'lib\apply.ps1')
        $src | Should -Match 'try \{ Save-ZebarClient [^\r\n]+\}\s+catch \{ Log '
    }
}

Describe 'Default browser' {
    BeforeAll { $script:base = 'TestRegistry:\https' }
    It 'reads the ProgId subkey of UserChoiceLatest before the stale UserChoice' {
        New-Item "$script:base\UserChoice" -Force | New-ItemProperty -Name ProgId -Value 'MSEdgeHTM' | Out-Null
        New-Item "$script:base\UserChoiceLatest\ProgId" -Force | New-ItemProperty -Name ProgId -Value 'ChromeHTML' | Out-Null
        Get-DefaultBrowserProgId $script:base | Should -Be 'ChromeHTML'
    }
    It 'falls back to UserChoice on builds without UserChoiceLatest' {
        Remove-Item "$script:base\UserChoiceLatest" -Recurse -Force
        Get-DefaultBrowserProgId $script:base | Should -Be 'MSEdgeHTM'
    }
    It 'maps browsers to their private-window switch' {
        Get-BrowserPrivateFlag 'C:\x\firefox.exe' | Should -Be '-private-window'
        Get-BrowserPrivateFlag 'C:\x\msedge.exe' | Should -Be '--inprivate'
        Get-BrowserPrivateFlag 'C:\x\brave.exe' | Should -Be '--incognito'
        Get-BrowserPrivateFlag '' | Should -Be '--incognito'
    }
}

Describe 'Theme set order' {
    It 'themes what is on screen, then the status and the background, then the rest' {
        $script:order = [Collections.Generic.List[string]]::new()
        Mock Read-Colors { @{} }; Mock Save-State {}; Mock Log {}
        Mock Get-Config { @{ themeTargets = @{ off = $false } } }
        Mock Read-State { @{ theme = 'old'; perTheme = @{ t = $TestDrive } } }
        Mock Get-ThemeTargets {
            [ordered]@{
                slow = @{ label = 'slow'; run = { $script:order.Add('slow') } }
                bar  = @{ label = 'bar'; fast = $true; run = { $script:order.Add('bar') } }
                off  = @{ label = 'off'; fast = $true; run = { $script:order.Add('off') } }
            }
        }
        Mock Write-Status { $script:order.Add("status:$([bool]$BumpTheme)") }
        Mock Set-Background { $script:order.Add('background') }
        Mock Set-OmarchyStateTheme {}
        Invoke-ThemeSet 't'
        $script:order -join ' ' | Should -Be 'bar status:True background slow'
    }
}

Describe 'Default background' {
    BeforeEach { Mock Get-ThemeBackgrounds { @('C:\w\0-winding-road.jpg', 'C:\w\1-quattro.jpg', 'C:\w\2-swirl-buck.jpg') } }
    It 'opens Tokyo Night on quattro, as shipped in config' {
        Get-DefaultBackground 'tokyo-night' | Should -Be 'C:\w\1-quattro.jpg'
    }
    It 'falls back to the first by name when the named one is missing or none is named' {
        Mock Get-Config { @{ defaultBackgrounds = @{ 'tokyo-night' = 'gone.jpg' } } }
        Get-DefaultBackground 'tokyo-night' | Should -Be 'C:\w\0-winding-road.jpg'
        Get-DefaultBackground 'catppuccin' | Should -Be 'C:\w\0-winding-road.jpg'
    }
}

Describe 'Gaps toggled off vs a gap of 0 in config.json' {
    BeforeAll { foreach ($f in 'animations', 'autotile') { . "$root\lib\$f.ps1" } }
    BeforeEach {
        $GlazeConfig = Join-Path $TestDrive "$([guid]::NewGuid()).yaml"
        $Data = Join-Path $TestDrive ([guid]::NewGuid())
        $Generated = Join-Path $Data 'generated'
        $script:state = @{}
        Mock Read-State { $script:state }
        Mock Save-State { $script:state = $s }
        Mock Save-File {}
        Mock Log {}
        Mock Get-Paths { @{} }
        Mock Read-Colors { @{ focused_border = '#7aa2f7' } }
        function Gap { if ((Get-Content -Raw $GlazeConfig) -match "inner_gap:\s*'(\d+)px'\s*# gaps") { [int]$Matches[1] } }
    }
    It 'keeps gaps off after Super + Shift + Backspace' {
        Mock Get-Config { @{ gap = 10; barHeight = 26 } }
        [void](Write-GlazeConfig 1)
        (Get-Content -Raw $GlazeConfig) -replace "'10px'(\s*# gaps)(?!:)", "'0px'`$1" | Set-Content $GlazeConfig
        [void](Write-GlazeConfig 1)
        Gap | Should -Be 0
    }
    It 'uses a new gap after config.json had 0' {
        Mock Get-Config { @{ gap = 0; barHeight = 26 } }
        [void](Write-GlazeConfig 1)
        Mock Get-Config { @{ gap = 8; barHeight = 26 } }
        [void](Write-GlazeConfig 1)
        Gap | Should -Be 8
    }
}

Describe 'Windows Terminal default profile' {
    BeforeEach {
        $script:JournalDir = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:JournalDir | Out-Null
        Set-Content (Join-Path $script:JournalDir 'journal.json') '{"entries":[]}'
        $script:JournalCache = $null
        $script:wtFile = Join-Path $TestDrive "wt-$([guid]::NewGuid()).json"
        function New-Wt($default, [object[]]$list) {
            $o = [ordered]@{ profiles = [ordered]@{ list = @($list) } }
            if ($default) { $o.defaultProfile = $default }
            Write-Json $script:wtFile $o
            Read-Json $script:wtFile
        }
        function Undo { foreach ($e in (Read-Journal).entries) { Restore-JournalEntry $e $script:JournalDir } }
        $wsl = '{2c4de342-38b7-51cf-b940-2309a097f518}'
    }
    It 'replaces Windows PowerShell with PowerShell 7, and uninstall puts it back' {
        $wt = New-Wt $WindowsPowerShellProfile @(@{ guid = $WindowsPowerShellProfile; name = 'Windows PowerShell' })
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile | Should -Be $PowerShellCoreProfile
        Write-Json $script:wtFile $wt
        Undo
        (Read-Json $script:wtFile).defaultProfile | Should -Be $WindowsPowerShellProfile
    }
    It 'sets one where there was none, and uninstall takes it back out' {
        $wt = New-Wt $null @()
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile | Should -Be $PowerShellCoreProfile
        Write-Json $script:wtFile $wt
        Undo
        (Read-Json $script:wtFile).PSObject.Properties.Name | Should -Not -Contain 'defaultProfile'
    }
    It 'leaves a default the person picked alone' {
        $wt = New-Wt $wsl @()
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile | Should -Be $wsl
        Test-Journaled "json|$script:wtFile|defaultProfile" | Should -BeFalse
    }
    It 'takes the PowerShell 7 Terminal lists when that one has its own guid' {
        $preview = '{a3a2e83a-884a-5379-baa8-16f193a13b21}'
        $wt = New-Wt $null @(@{ guid = $preview; name = 'PowerShell 7 Preview'; source = 'Windows.Terminal.PowershellCore' })
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile | Should -Be $preview
    }
    It 'leaves the default alone when PowerShell 7 is hidden in Terminal' {
        $wt = New-Wt $WindowsPowerShellProfile @(@{ guid = $PowerShellCoreProfile; source = 'Windows.Terminal.PowershellCore'; hidden = $true })
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile | Should -Be $WindowsPowerShellProfile
    }
    It 'does it once: a later apply keeps a default changed back since' {
        $wt = New-Wt $WindowsPowerShellProfile @()
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile = $WindowsPowerShellProfile
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile | Should -Be $WindowsPowerShellProfile
    }
    It 'uninstall keeps a default changed after install' {
        $wt = New-Wt $WindowsPowerShellProfile @()
        Set-TerminalDefaultProfile $script:wtFile $wt
        $wt.defaultProfile = $wsl
        Write-Json $script:wtFile $wt
        Undo
        (Read-Json $script:wtFile).defaultProfile | Should -Be $wsl
    }
}

Describe 'Windows Terminal profiles' {
    BeforeEach {
        $script:JournalDir = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory $script:JournalDir | Out-Null
        Set-Content (Join-Path $script:JournalDir 'journal.json') '{"entries":[]}'
        $script:JournalCache = $null
        $PathsFile = Join-Path $TestDrive 'paths.json'
        $script:wtFile = Join-Path $TestDrive "wt-$([guid]::NewGuid())\settings.json"
        Mock Get-FontFamily { 'JetBrainsMono Nerd Font' }
        Mock Test-FontInstalled { $true }
        $p = @{ wt = 'wt.exe'; pwsh = 'C:\Program Files\PowerShell\7\pwsh.exe'; wtSettings = $script:wtFile }
    }
    It 'adds Omarchy Shell, never elevated, for every tab winarchy opens' {
        New-Item -ItemType Directory -Force (Split-Path $script:wtFile) | Out-Null
        Write-Json $script:wtFile ([ordered]@{ profiles = [ordered]@{ defaults = [ordered]@{ elevate = $true }; list = @() } })
        Set-TerminalProfiles $p
        $shell = (Read-Json $script:wtFile).profiles.list | Where-Object guid -eq $ShellProfile
        $shell.name | Should -Be 'Omarchy Shell'
        $shell.elevate | Should -BeFalse
        $shell.hidden | Should -BeTrue
        # Every profile winarchy launches opts out of elevation.
        @((Read-Json $script:wtFile).profiles.list | Where-Object { $_.elevate -ne $false }).Count | Should -Be 0
    }
    It 'starts settings.json when Terminal has never run, and the ini then names the profile' {
        Mock Get-TerminalSettingsTarget { $script:wtFile }
        $p.wtSettings = $null
        Set-TerminalProfiles $p
        Test-Path $script:wtFile | Should -BeTrue
        $p.wtSettings | Should -Be $script:wtFile
        (Read-Json $script:wtFile).profiles.list.guid | Should -Contain $ShellProfile
        (Read-Json $PathsFile).wtSettings | Should -Be $script:wtFile
    }
    It 'skips the profiles without Terminal' {
        Mock Get-TerminalSettingsTarget { $script:wtFile }
        $p.wtSettings = $null; $p.wt = $null
        Set-TerminalProfiles $p
        Test-Path $script:wtFile | Should -BeFalse
    }
    It 'sets the Nerd Font as the default face once, keeping a face already set' {
        New-Item -ItemType Directory -Force (Split-Path $script:wtFile) | Out-Null
        Write-Json $script:wtFile ([ordered]@{ profiles = [ordered]@{ list = @() } })
        Set-TerminalProfiles $p
        (Read-Json $script:wtFile).profiles.defaults.font.face | Should -Be 'JetBrainsMono Nerd Font'
        Write-Json $script:wtFile ([ordered]@{ profiles = [ordered]@{ defaults = [ordered]@{ font = [ordered]@{ face = 'Consolas' } }; list = @() } })
        Set-TerminalProfiles $p
        (Read-Json $script:wtFile).profiles.defaults.font.face | Should -Be 'Consolas'
    }
    It 'leaves the face alone when the font is not installed' {
        Mock Test-FontInstalled { $false }
        New-Item -ItemType Directory -Force (Split-Path $script:wtFile) | Out-Null
        Write-Json $script:wtFile ([ordered]@{ profiles = [ordered]@{ list = @() } })
        Set-TerminalProfiles $p
        (Read-Json $script:wtFile).profiles.defaults.font | Should -BeNullOrEmpty
    }
}

Describe 'Terminal launches from AutoHotkey' {
    BeforeAll { $envAhk = Get-Content -Raw (Join-Path $root 'ahk\lib\env.ahk') }
    It 'opens every tab on the Omarchy Shell profile' {
        $envAhk | Should -Match '(?s)RunInTerminal\(.*?Run TerminalTabLine\('
        $envAhk | Should -Match "(?s)TerminalTabLine\(title.*?new-tab' WtProfileArg\(\)"
        $envAhk | Should -Match '(?s)RunWt\(.*?Run WtLine\(args\)'
        $envAhk | Should -Match '(?s)WtLine\(args\) \{.*?WtProfileArg\(\)'
        $envAhk | Should -Match 'Env\("wtProfile"\)'
    }
}

Describe 'Paths with an apostrophe' {
    BeforeAll { . "$root\lib\autotile.ps1" }
    It 'escapes it in the auto-tiling startup command (YAML single quotes)' {
        $Code = "C:\Users\O'Brien\AppData\Local\winarchy"
        $line = ConvertTo-AutoTileStartup @{ autoTiling = @{ enabled = $true } } "C:\Users\O'Brien\cli\glazewm.exe"
        $line | Should -BeLike "*O''Brien*winarchy*autotile-watch.ps1*O''Brien*glazewm.exe*"
        ($line -replace "''", '') | Should -Not -Match "O'B"
        # Never a visible console: Windows Terminal would otherwise hold it on screen.
        $line | Should -BeLike "*shell-exec conhost.exe --headless pwsh *"
    }
}

Describe 'Auto-tiling: split direction and full-size windows' {
    BeforeAll {
        . "$root\lib\autotile.ps1"
        $win = { param($state = 'tiling') [pscustomobject]@{ type = 'window'; id = [guid]::NewGuid().ToString(); state = [pscustomobject]@{ type = $state } } }
        $split = { [pscustomobject]@{ type = 'split'; id = 's'; children = @((& $win), (& $win)) } }
        $ws = { param($id, $dir, $kids) [pscustomobject]@{ type = 'workspace'; id = $id; tilingDirection = $dir; children = @($kids) } }
        $mon = { param($w, $h, $wss) [pscustomobject]@{ type = 'monitor'; width = $w; height = $h; children = @($wss) } }
    }
    It 'sets a landscape workspace with one window or none back to horizontal' {
        $mons = @(& $mon 3840 2160 @(
            (& $ws 'empty' 'vertical' @()),
            (& $ws 'one' 'vertical' @((& $win))),
            (& $ws 'two' 'vertical' @((& $win), (& $win))),
            (& $ws 'ok' 'horizontal' @((& $win))),
            (& $ws 'lone-split' 'vertical' @((& $split)))))
        @(Get-DirectionFixes $mons) | Should -Be @('empty', 'one')
    }
    It 'wants vertical on a portrait monitor' {
        $mons = @(& $mon 1440 2560 @((& $ws 'p' 'horizontal' @((& $win))), (& $ws 'q' 'vertical' @())))
        @(Get-DirectionFixes $mons) | Should -Be @('p')
    }
    It 'counts only tiling windows' {
        $mons = @(& $mon 2560 1440 @((& $ws 'f' 'vertical' @((& $win), (& $win 'floating'), (& $win 'minimized')))))
        @(Get-DirectionFixes $mons) | Should -Be @('f')
    }
    It 'tiles a full-size window with a resizing frame, not real fullscreen' {
        $full = [pscustomobject]@{ state = [pscustomobject]@{ type = 'fullscreen'; maximized = $false } }
        Test-TileFullSize $full 0x16CF0000 | Should -BeTrue     # WS_OVERLAPPEDWINDOW-ish: has WS_THICKFRAME
        Test-TileFullSize $full 0x96000000 | Should -BeFalse    # WS_POPUP, borderless
        $max = [pscustomobject]@{ state = [pscustomobject]@{ type = 'fullscreen'; maximized = $true } }
        Test-TileFullSize $max 0x16CF0000 | Should -BeFalse
        Test-TileFullSize ([pscustomobject]@{ state = [pscustomobject]@{ type = 'tiling' } }) 0x16CF0000 | Should -BeFalse
    }
}

Describe 'Terminal paste' {
    BeforeAll { $wm = Get-Content -Raw (Join-Path $root 'ahk\winarchy.ahk') }
    It 'sends a picture or file through Windows Terminal''s own paste on Ctrl+V' {
        $wm | Should -Match '(?s)TerminalPaste\(keys\) \{.*?keys = "\^v" && WinActive\("ahk_exe WindowsTerminal\.exe"\).*?keys := "\^\+v"'
    }
}

Describe 'Doctor: Windows Terminal' {
    BeforeAll { . "$root\lib\doctor.ps1" }
    It 'names elevation in the defaults or the default profile, and nothing otherwise' {
        $mk = { param($defaults, $list, $default) [pscustomobject]@{ defaultProfile = $default; profiles = [pscustomobject]@{ defaults = $defaults; list = $list } } }
        Get-TerminalElevation (& $mk ([pscustomobject]@{ elevate = $true }) @() $null) | Should -Be 'every profile (Defaults)'
        Get-TerminalElevation (& $mk ([pscustomobject]@{}) @([pscustomobject]@{ guid = '{a}'; name = 'PowerShell'; elevate = $true }) '{a}') | Should -Be 'your default profile (PowerShell)'
        Get-TerminalElevation (& $mk ([pscustomobject]@{}) @([pscustomobject]@{ guid = '{a}'; name = 'PowerShell' }) '{a}') | Should -BeNullOrEmpty
    }
    It 'lists the Omarchy profiles a settings file lacks' {
        $wt = [pscustomobject]@{ profiles = [pscustomobject]@{ list = @([pscustomobject]@{ guid = $AgentProfile }, [pscustomobject]@{ guid = $ShellProfile }) } }
        @(Get-MissingTerminalProfiles $wt) | Should -Be @('Omarchy Screensaver', 'Omarchy About')
    }
}

Describe 'Clear-AgentSessionEnv' {
    BeforeEach {
        $saved = @{}
        foreach ($n in 'CLAUDECODE', 'NO_COLOR', 'GIT_EDITOR', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_PID', 'WINARCHY_TEST_KEEP') {
            $saved[$n] = [Environment]::GetEnvironmentVariable($n)
        }
    }
    AfterEach {
        foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
    }
    It 'drops what a Claude Code shell added, and nothing else' {
        $env:CLAUDECODE = '1'; $env:NO_COLOR = '1'; $env:GIT_EDITOR = 'true'
        $env:CLAUDE_CODE_SESSION_ID = 'x'; $env:CLAUDE_PID = '1'; $env:WINARCHY_TEST_KEEP = 'kept'
        Mock Get-ChildItem { 'CLAUDECODE', 'NO_COLOR', 'GIT_EDITOR', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_PID', 'WINARCHY_TEST_KEEP' |
            ForEach-Object { [pscustomobject]@{ Name = $_ } } } -ParameterFilter { $Path -eq 'Env:' }
        Clear-AgentSessionEnv
        foreach ($n in 'CLAUDECODE', 'NO_COLOR', 'GIT_EDITOR', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_PID') {
            [Environment]::GetEnvironmentVariable($n) | Should -BeNullOrEmpty -Because $n
        }
        $env:WINARCHY_TEST_KEEP | Should -Be 'kept'
    }
    It 'leaves NO_COLOR alone outside a Claude Code shell' {
        Remove-Item Env:CLAUDECODE -ErrorAction SilentlyContinue
        $env:NO_COLOR = '1'
        Clear-AgentSessionEnv
        $env:NO_COLOR | Should -Be '1'
    }
}
