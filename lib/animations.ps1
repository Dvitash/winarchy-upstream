# Which GlazeWM runs. The official one stays installed and is the fallback for both others:
# - Window animations (experimental): GlazeWM built from its open animation pull request
#   (glzr-io/glazewm#1392), which animates with DWM-thumbnail stand-ins inside the WM.
#   `winarchy animations on|off` switches to it and back. Setup downloads the build
#   .github/workflows/prebuilt.yml published for the pinned commit (GPL-3.0, released with
#   its complete source); `winarchy animations build`, or a commit with no published build,
#   compiles it on this PC instead.
# - Winarchy's GlazeWM (config glazewmBuild "fork"): Dvitash/glazewm, GlazeWM with
#   winarchy's fixes, downloaded from that repo's release of the commit default/prebuilt.json
#   pins. Animations, when on, still win: that build has its own fork underneath.

$AnimDir = Join-Path $Data 'glazewm-animations'
$AnimSrc = Join-Path $Data 'build\glazewm'
$SwitchFlag = Join-Path $Data 'generated\glazewm-switch.flag'

# All three of its files ($AnimFiles), or $null: Defender can take any one of them, and a
# build missing one is put back (Restore-AnimationFiles) rather than run.
function Get-AnimationBuild {
    $exe = Join-Path $AnimDir 'glazewm.exe'
    foreach ($f in $AnimFiles.Values) { if (-not (Test-Path (Join-Path $AnimDir $f))) { return $null } }
    $info = Read-Json (Join-Path $AnimDir 'build.json')
    [ordered]@{ exe = $exe; cli = Join-Path $AnimDir 'cli\glazewm.exe'; commit = $info.commit; built = $info.built }
}

$VcOverride = '--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
$BuildTools = @(
    @{ name = 'Git'; id = 'Git.Git'; test = { [bool](Get-Command git -ErrorAction SilentlyContinue) } }
    # ~/.cargo/bin too: a terminal opened before Rust was installed lacks it on PATH, and
    # winget's rustup-init on a PC that has Rust re-downloads the whole toolchain.
    @{ name = 'Rust'; id = 'Rustlang.Rustup'; test = {
            $bin = Join-Path $env:USERPROFILE '.cargo\bin'
            ((Get-Command rustup -ErrorAction SilentlyContinue) -or (Test-Path (Join-Path $bin 'rustup.exe'))) -and
                ((Get-Command cargo -ErrorAction SilentlyContinue) -or (Test-Path (Join-Path $bin 'cargo.exe'))) } }
    @{ name = 'Visual C++ build tools'; id = 'Microsoft.VisualStudio.2022.BuildTools'; override = $VcOverride; test = {
            $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
            (Test-Path $vswhere) -and [bool](& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath) } }
)

function Get-MissingBuildTools { @($BuildTools | Where-Object { -not (& $_.test) }) }

function Test-BuildTools {
    Get-MissingBuildTools | ForEach-Object {
        $override = if ($_.override) { ' --override "{0}"' -f $_.override } else { '' }
        '{0}:  winget install -e --id {1}{2}' -f $_.name, $_.id, $override
    }
}

# winget installs them; the new PATH entries only reach this session by reading them back.
function Install-BuildTools {
    foreach ($t in Get-MissingBuildTools) {
        Log "installing $($t.name) (for the animation build)"
        $a = @(Get-WingetArgs install $t.id $null)
        if ($t.override) { $a += @('--override', $t.override) }
        $r = Invoke-Unattended 'winget' $a 3600
        if (-not $r.Ok -and $r.Code -notin $WingetExitOk) { Log "$($t.name): winget $($r.Reason)" }
    }
    Update-ProcessPath
    $env:Path += ';' + (Join-Path $env:USERPROFILE '.cargo\bin')
}

$AnimBuildLog = Join-Path $Data 'logs\glazewm-build.log'

# Installed already, asked without the network (`rustup run` may install a missing one).
# Listed with the host: "nightly-x86_64-pc-windows-msvc", which a dated
# "nightly-2026-07-20-x86_64-pc-windows-msvc" must not pass for.
function Test-RustToolchain([string]$name) {
    $list = @(rustup toolchain list 2>$null)
    [bool]($list -match "^$([regex]::Escape($name))-[a-z0-9_]+-pc-windows-")
}

# Text of a file another process is still writing.
function Read-SharedText([string]$path) {
    try {
        $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
        try { [IO.StreamReader]::new($fs).ReadToEnd() } finally { $fs.Dispose() }
    } catch { '' }
}

# How far cargo is, from its output so far: crates started, and the latest one.
function Get-BuildProgress([string]$text) {
    $m = [regex]::Matches($text, '(?m)^\s*Compiling (\S+)')
    @{ done = $m.Count; crate = $(if ($m.Count) { $m[$m.Count - 1].Groups[1].Value } else { '' }) }
}

# Runs rustup or cargo in $AnimSrc with its output added to the build log instead of the
# console (nightly cargo prints screens of manifest warnings about the fork's crates). With
# a $total, cargo's "Compiling" lines drive a progress bar meanwhile.
function Invoke-BuildTool([string]$tool, [string[]]$arguments, [int]$total = 0) {
    $exe = (Get-Command $tool -ErrorAction Stop).Source
    $out = "$AnimBuildLog.out"; $err = "$AnimBuildLog.err"
    Add-Content -LiteralPath $AnimBuildLog -Value "`n> $tool $($arguments -join ' ')"
    $proc = Start-Process -FilePath $exe -ArgumentList (ConvertTo-ArgString $arguments) -WorkingDirectory $AnimSrc `
        -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $shown = -1
    while (-not $proc.WaitForExit(500)) {
        if ($total -le 0) { continue }
        $s = Get-BuildProgress (Read-SharedText $err)
        if ($s.done -ne $shown) { $shown = $s.done; Write-UiProgress 'compiling' ([Math]::Min($s.done, $total - 1)) $total $s.crate }
    }
    $ok = $proc.ExitCode -eq 0
    if ($total -gt 0 -and -not [Console]::IsOutputRedirected) {
        if ($ok) { Write-UiProgress 'compiling' $total $total 'done' } elseif ($shown -ge 0) { Write-Host '' }
    }
    foreach ($f in $out, $err) {
        if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f | Add-Content -LiteralPath $AnimBuildLog; Remove-Item -LiteralPath $f -Force }
    }
    $ok
}

# glazewm + cli + watcher. Cargo.lock's package count stands in for the crates to compile
# (it lists other platforms' too, so the bar ends with a jump).
function Invoke-CargoBuild([string]$toolchain) {
    $total = @(Select-String -LiteralPath (Join-Path $AnimSrc 'Cargo.lock') -Pattern '^\[\[package\]\]' -ErrorAction SilentlyContinue).Count
    Invoke-BuildTool cargo @("+$toolchain", 'build', '--release', '--locked', '--color', 'never', '-p', 'wm', '-p', 'wm-cli', '-p', 'wm-watcher') ([Math]::Max($total, 1))
}

# The build of the pinned commit is installed (built here or downloaded).
function Test-AnimationBuildInPlace {
    $b = Get-AnimationBuild
    [bool]($b -and $b.commit -eq (Get-Config).animations.source.commit)
}

# The build for the pinned commit is on disk already (a reinstall, or Defender took the
# installed copy): installing it needs no compiler.
function Test-AnimationBuildOutput {
    (Test-Path (Join-Path $AnimSrc 'target\release\glazewm.exe')) -and
        (Read-Json (Join-Path $AnimDir 'build.json')).commit -eq (Get-Config).animations.source.commit
}

# Clones the pinned commit, builds glazewm + cli + watcher, installs them next to each
# other in ~/.winarchy/glazewm-animations (the same layout as the official install).
function Invoke-AnimationBuild {
    $src = (Get-Config).animations.source
    $missing = @(Test-BuildTools)
    if ($missing) {
        Write-Host 'Building the animation version of GlazeWM needs:' -ForegroundColor Yellow
        $missing | ForEach-Object { Write-Host "  $_" }
        throw 'build tools missing (see above), then run: winarchy animations build'
    }
    Log "building GlazeWM with animations from $($src.repo)@$($src.commit.Substring(0, 12)) (about 10 minutes)"
    New-Item -ItemType Directory -Force $AnimSrc | Out-Null
    Push-Location $AnimSrc
    try {
        if (-not (Test-Path '.git')) { git init --quiet; git remote add origin "https://github.com/$($src.repo).git" }
        git fetch --quiet --depth 1 origin $src.commit
        if ($LASTEXITCODE) { throw "git fetch of $($src.commit) failed" }
        git checkout --quiet --force FETCH_HEAD
        # build.rs embeds the version: keep it in step with the official GlazeWM it is based on.
        $env:VERSION_NUMBER = $src.version
        New-Item -ItemType Directory -Force (Split-Path $AnimBuildLog) | Out-Null
        Set-Content -LiteralPath $AnimBuildLog -Value "GlazeWM animation build, $($src.repo)@$($src.commit), $(Get-Date -Format s)"
        $built = $false
        foreach ($toolchain in @('nightly', $src.fallbackToolchain) | Where-Object { $_ }) {
            # A toolchain already here is used as it is: updating nightly is ~100 MB every build.
            # Only when it can't build the pinned commit is it updated, and tried once more.
            $had = Test-RustToolchain $toolchain
            if (-not $had) {
                Log "installing Rust $toolchain"
                if (-not (Invoke-BuildTool rustup @('toolchain', 'install', $toolchain, '--profile', 'minimal', '--no-self-update'))) { continue }
            }
            Log "compiling with Rust $toolchain (log: $AnimBuildLog)"
            if (Invoke-CargoBuild $toolchain) { $built = $true; break }
            if ($had) {
                Log "updating Rust $toolchain and trying again"
                if ((Invoke-BuildTool rustup @('toolchain', 'install', $toolchain, '--profile', 'minimal', '--no-self-update')) -and (Invoke-CargoBuild $toolchain)) { $built = $true; break }
            }
            Log "build with $toolchain failed"
        }
        if (-not $built) {
            Write-Host "    last lines of $($AnimBuildLog):" -ForegroundColor Yellow
            Get-Content -LiteralPath $AnimBuildLog -Tail 25 | ForEach-Object { Write-Host "      $_" -ForegroundColor DarkGray }
            throw "the GlazeWM animation build failed (log: $AnimBuildLog)"
        }
        Install-AnimationFiles
        Write-Json (Join-Path $AnimDir 'build.json') ([ordered]@{ repo = $src.repo; commit = $src.commit; built = (Get-Date).ToString('s') })
        Log "animation build ready: $AnimDir"
    } finally { Pop-Location; Remove-Item Env:VERSION_NUMBER -ErrorAction SilentlyContinue }
}

# build output -> installed name
$AnimFiles = [ordered]@{ 'glazewm.exe' = 'glazewm.exe'; 'glazewm-watcher.exe' = 'glazewm-watcher.exe'; 'glazewm-cli.exe' = 'cli\glazewm.exe' }

# Its files can't be replaced while it runs.
function Assert-AnimationBuildStopped {
    $running = Get-Process glazewm -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$AnimDir*" }
    if ($running) { throw 'the animation build is running: winarchy animations off, then try again' }
}

# Copies the build output into place (after a build, or to put back what antivirus removed).
function Install-AnimationFiles {
    $out = Join-Path $AnimSrc 'target\release'
    if (-not (Test-Path (Join-Path $out 'glazewm.exe'))) { throw 'no animation build to install: winarchy animations build (about 10 minutes)' }
    Assert-AnimationBuildStopped
    New-Item -ItemType Directory -Force (Join-Path $AnimDir 'cli') | Out-Null
    foreach ($f in $AnimFiles.GetEnumerator()) { Copy-Item -Force (Join-Path $out $f.Key) (Join-Path $AnimDir $f.Value) }
}

# The published build of the pinned commit, or $null: none yet, or config.json points
# animations.source at another commit (that one is built here).
function Get-AnimationPrebuilt {
    $pin = Get-Prebuilt 'glazewm-animations'
    if ($pin -and $pin.commit -eq (Get-Config).animations.source.commit) { $pin }
}

# Downloads a pinned GlazeWM zip (the installed layout: glazewm.exe, glazewm-watcher.exe,
# cli\glazewm.exe) into $dir, no compiler needed. Each file goes from the zip straight to
# its path: unpacked anywhere else (%TEMP%), Defender scans it and, once it has flagged the
# build, blocks it there. build.json ($info) comes last.
function Install-GlazeZip($pin, [string]$dir, $info) {
    $zipFile = Join-Path ([IO.Path]::GetTempPath()) "winarchy-glazewm-$([guid]::NewGuid().ToString('N')).zip"
    $zip = $null
    try {
        Save-PinnedFile $pin.url $pin.sha256 $zipFile
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($zipFile)
        $entries = @{}
        foreach ($e in $zip.Entries) { $entries[$e.FullName -replace '/', '\'] = $e }
        foreach ($f in $AnimFiles.Values) { if (-not $entries[$f]) { throw "the download has no $f" } }
        # Gone until all three are in: a half-replaced set must not pass for the pinned build.
        Remove-Item -LiteralPath (Join-Path $dir 'build.json') -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force (Join-Path $dir 'cli') | Out-Null
        foreach ($f in $AnimFiles.Values) { [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[$f], (Join-Path $dir $f), $true) }
        Write-Json (Join-Path $dir 'build.json') $info
    } finally {
        if ($zip) { $zip.Dispose() }
        Remove-Item -LiteralPath $zipFile -Force -ErrorAction SilentlyContinue
    }
}

# The published animation build, put in place.
function Install-AnimationPrebuilt($pin) {
    Assert-AnimationBuildStopped
    Log "downloading the GlazeWM animation build ($($pin.commit.Substring(0, 12)))"
    Install-GlazeZip $pin $AnimDir ([ordered]@{ repo = $pin.source; commit = $pin.commit; built = (Get-Date).ToString('s'); prebuilt = $pin.url })
    Log "animation build ready: $AnimDir (downloaded)"
}

# Puts back a build that is gone (Defender took it): the one built here, else the download.
function Restore-AnimationFiles {
    if (Test-Path (Join-Path $AnimSrc 'target\release\glazewm.exe')) { return Install-AnimationFiles }
    if ($pin = Get-AnimationPrebuilt) { return Install-AnimationPrebuilt $pin }
    Install-AnimationFiles
}

# Defender's behaviour model can quarantine the build (Behavior:Win32/Persistence.A!ml): it
# is unsigned, built on this PC and starts at every login. Defender keeps a record of it.
function Get-AnimationQuarantine {
    try { @(Get-MpThreatDetection -ErrorAction Stop | Where-Object { "$($_.Resources)" -like "*$AnimDir*" }) } catch { @() }
}

function Test-DefenderActive {
    try { [bool](Get-MpComputerStatus -ErrorAction Stop).RealTimeProtectionEnabled } catch { $false }
}

function Test-AnimationExclusionNeeded { (Test-DefenderActive) -and -not (Test-Journaled 'defender|animations') }

# One UAC prompt: a Defender exclusion for the build's three files only (not the folder),
# journaled so uninstall takes it back out. Paths need not exist yet: added before the
# files are copied, Defender never gets a look at them.
function Add-AnimationExclusion {
    $paths = @($AnimFiles.Values | ForEach-Object { Join-Path $AnimDir $_ })
    $list = ($paths | ForEach-Object { ConvertTo-PsLiteral $_ }) -join ','
    Write-Host 'Windows will ask for admin permission (Defender exclusions are admin-only).'
    Start-Process (Get-Paths).powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $(ConvertTo-EncodedCommand "Add-MpPreference -ExclusionPath $list")"
    [void](Add-JournalEntry @{ kind = 'defender'; key = 'defender|animations'; paths = $paths })
    Log 'Defender: the animation build is excluded from scanning'
}

# After `animations build`: asked, never assumed (-Yes skips it), since it lowers Defender's guard.
function Request-AnimationExclusion {
    if ($script:AssumeYes -or -not (Test-AnimationExclusionNeeded)) { return }
    Write-Host 'Windows Defender may remove this build: it is unsigned and made on this PC.' -ForegroundColor Yellow
    if (Read-YesNo 'Exclude its three files from Defender scanning (one admin prompt)?' $true) { Add-AnimationExclusion }
    else { Write-Host '    If it disappears later: winarchy animations allow' }
}

# A reinstall that kept animations on: uninstall took the exclusion back out, and Defender
# flags the Run key pointing at the unsigned build (Persistence.A) and removes the build.
# So the install starts the official GlazeWM; its last step (Invoke-AnimationOffer) asks to
# turn them back on, exclusion first.
function Suspend-AnimationsUntilAllowed {
    if (-not (Get-Config).animations.enabled -or -not (Get-AnimationBuild) -or -not (Test-AnimationExclusionNeeded)) { return }
    Set-Animations $false
    Log 'window animations: off until the end of the install (Defender exclusion first)'
}

# Everything window animations need, in one go: build tools, the build (or the one on disk),
# the Defender exclusion, the admin game helper (the build can't have UI access, so the
# helper carries Super+1..0 over admin windows), then switch.
function Invoke-AnimationSetup {
    if (Test-AnimationExclusionNeeded) { Add-AnimationExclusion }
    if (Test-AnimationBuildInPlace) {
        Log 'animation build: already in place'
    } elseif (Test-AnimationBuildOutput) {
        Install-AnimationFiles; Log 'animation build installed from the earlier build'
    } else {
        $done = $false
        if ($pin = Get-AnimationPrebuilt) {
            try { Install-AnimationPrebuilt $pin; $done = $true }
            catch { Log "animation build download failed ($($_.Exception.Message)): building it here instead" }
        }
        if (-not $done) {
            Install-BuildTools
            Invoke-AnimationBuild
        }
    }
    # Without it animations still work; only the keys over admin windows don't (doctor says so).
    if (-not (Test-GameHelperCurrent)) {
        try { Enable-GameHelper } catch { Log "game helper not set up ($($_.Exception.Message)): winarchy game-setup" }
    }
    Invoke-Animations 'on'
}

# What the install says before asking: the good and the bad in plain words, so the choice
# is an informed one. Only the cost differs between a first build and a restore.
function Get-AnimationPitch([bool]$ready, [string[]]$tools, [bool]$prebuilt) {
    $cost = if ($ready) { 'It is already built on this PC, so turning it back on takes a few seconds.' }
    elseif ($prebuilt) { 'It downloads a ready-made build (a few MB), so it takes a few seconds.' }
    elseif ($tools) {
        $size = if ($tools -match 'Visual C\+\+') { 'several GB' } else { 'a few hundred MB' }
        "It is built on this PC: first it installs $($tools -join ', ') (free, $size), then compiles for about 10 minutes."
    }
    else { 'It is built on this PC: about 10 minutes of compiling, and you can keep working meanwhile.' }
    @(
        'Omarchy on Linux glides windows into place: they zoom in when they open and slide'
        'when they move or resize. Windows can do that too, with a test version of GlazeWM'
        '(the window manager) that has animations added.'
        ''
        'The good:'
        '  + Windows open, move and resize smoothly, like on Omarchy. Your keys stay the same.'
        '  + Easy to undo: "winarchy animations off", or Toggle > Window Animations in the menu.'
        '  + If it crashes twice in 5 minutes, or Defender removes it, winarchy switches back to'
        '    the normal GlazeWM by itself.'
        ''
        'The catch:'
        '  - It is experimental: movement can look a little janky now and then.'
        "  - $cost"
        '  - It is not signed, so Windows Defender may remove it. winarchy asks Windows to'
        '    leave just its three files alone (an admin prompt; uninstall takes that back out).'
        '  - Windows gives unsigned programs no keys while an admin window is in front, like a'
        '    game run as administrator. A small helper passes Super + 1..0 through (another admin prompt).'
        ''
        'You can add it any time later with: winarchy animations setup'
    )
}

# The install's last step: opt-in, since it is experimental and heavy. A build already on
# disk turns the question into a quick restore, so there the default flips to yes.
function Invoke-AnimationOffer {
    if ((Get-Config).animations.enabled -and (Get-AnimationBuild)) { return }
    Write-Step 'Window animations (optional, experimental)'
    if ($script:AssumeYes) { Write-Ok 'Skipped (unattended): winarchy animations setup adds them.'; return }
    $ready = (Test-AnimationBuildOutput) -or (Test-AnimationBuildInPlace)
    $prebuilt = -not $ready -and [bool](Get-AnimationPrebuilt)
    $tools = if ($ready -or $prebuilt) { @() } else { @(Get-MissingBuildTools | ForEach-Object name) }
    Write-Host ''
    foreach ($line in Get-AnimationPitch $ready $tools $prebuilt) {
        $color = switch -Wildcard ($line) { '  + *' { 'Green' } '  - *' { 'Yellow' } default { 'Gray' } }
        Write-Host "    $line" -ForegroundColor $color
    }
    Write-Host ''
    $q = if ($ready) { 'Turn window animations back on?' } else { 'Add window animations?' }
    if (-not (Read-YesNo $q $ready)) { Write-Ok 'Skipped: winarchy animations setup adds them any time.'; return }
    try { Invoke-AnimationSetup; Write-Ok 'Window animations on (winarchy animations off turns them off).' }
    catch {
        Log "animations: FAILED: $($_.Exception.Message)"
        Add-Unfinished "window animations not set up ($($_.Exception.Message)); the official GlazeWM is running. Try again: winarchy animations setup"
    }
}

# Which GlazeWM should run: the animation build when animations are on and it exists, else
# Winarchy's build when config glazewmBuild selects it and it is installed, else the
# official one.
function Get-SelectedGlazeWM($p) {
    $cfg = Get-Config
    if ($cfg.animations.enabled -and ($b = Get-AnimationBuild)) { return $b }
    if ($cfg.glazewmBuild -eq 'fork' -and ($f = Get-ForkBuild)) { return $f }
    [ordered]@{ exe = $p.glazewmOfficial; cli = $p.glazewmCliOfficial }
}

# --- Winarchy's GlazeWM build (config glazewmBuild "fork") --------------------------------
# Dvitash/glazewm publishes one immutable release per commit (tag winarchy-<commit>, asset
# glazewm-windows-x64.zip); default/prebuilt.json "glazewm-fork" pins the commit, url and
# SHA-256. Every commit gets a folder of its own, so the next one installs while this one
# runs, and the following apply (or login) switches over.
$ForkRoot = Join-Path $Data 'glazewm-fork'

# The pinned release, or $null while default/prebuilt.json pins none (the official GlazeWM runs).
function Get-ForkPin {
    $pin = Get-Prebuilt 'glazewm-fork'
    if ($pin -and $pin.commit -match '^[0-9a-f]{40}$') { $pin }
}

# The pinned build with all its files in place, else $null.
function Get-ForkBuild {
    if (-not ($pin = Get-ForkPin)) { return $null }
    $dir = Join-Path $ForkRoot $pin.commit
    foreach ($f in $AnimFiles.Values) { if (-not (Test-Path (Join-Path $dir $f))) { return $null } }
    $info = Read-Json (Join-Path $dir 'build.json')
    if ($info.sha256 -ne $pin.sha256) { return $null }
    [ordered]@{ exe = Join-Path $dir 'glazewm.exe'; cli = Join-Path $dir 'cli\glazewm.exe'; commit = $pin.commit; tag = $pin.tag; installed = $info.installed }
}

function Install-ForkBuild {
    if (-not ($pin = Get-ForkPin)) { throw 'no Winarchy GlazeWM release is pinned (default/prebuilt.json "glazewm-fork")' }
    $dir = Join-Path $ForkRoot $pin.commit
    Log "downloading Winarchy's GlazeWM ($($pin.source) $($pin.tag))"
    Install-GlazeZip $pin $dir ([ordered]@{ repo = $pin.source; commit = $pin.commit; tag = $pin.tag; version = $pin.version; url = $pin.url; sha256 = $pin.sha256; installed = (Get-Date).ToString('s') })
    Log "Winarchy's GlazeWM ready: $dir"
}

# install, update and doctor -Fix (Install-Dependencies): the selected build, downloaded
# when it is missing. Offline or a bad download: the official GlazeWM keeps running.
function Install-ForkStep {
    if ((Get-Config).glazewmBuild -ne 'fork' -or -not (Get-ForkPin) -or (Get-ForkBuild)) { return }
    Write-Step "Winarchy's GlazeWM"
    try { Install-ForkBuild; Write-Ok "installed $((Get-ForkPin).tag)" }
    catch { Add-Unfinished "Winarchy's GlazeWM not installed ($($_.Exception.Message)); the official GlazeWM runs meanwhile. Try again: winarchy glazewm fork" }
}

# Earlier commits' folders, once nothing runs from them and login no longer starts them
# ($keep: the GlazeWM now selected). The pinned one stays, selected or not.
function Remove-StaleForkBuilds([string]$keep) {
    if (-not (Test-Path -LiteralPath $ForkRoot)) { return }
    $pinned = (Get-ForkPin).commit
    $inUse = @(@($keep) + @(Get-Process glazewm, glazewm-watcher -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Path } catch {} }) | Where-Object { $_ })
    foreach ($d in Get-ChildItem -LiteralPath $ForkRoot -Directory) {
        if ($d.Name -eq $pinned -or ($inUse | Where-Object { $_.StartsWith("$($d.FullName)\", [StringComparison]::OrdinalIgnoreCase) })) { continue }
        Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue
        Log "Winarchy's GlazeWM $($d.Name): removed (an earlier pin)"
    }
}

function Invoke-GlazeWMBuild([string]$action) {
    switch ($action) {
        'fork' {
            if (-not (Get-ForkBuild)) { Install-ForkBuild }
            Set-ConfigValue 'glazewmBuild' 'fork'; Use-Lock { Invoke-Apply }
        }
        'official' { Set-ConfigValue 'glazewmBuild' 'official'; Use-Lock { Invoke-Apply } }
        default {
            $cfg = Get-Config
            $pin = Get-ForkPin
            $f = Get-ForkBuild
            "selected:          $(if ($cfg.glazewmBuild -eq 'fork') { 'fork' } else { 'official' })$(if ($cfg.animations.enabled -and (Get-AnimationBuild)) { ' (window animations are on: their build runs instead)' })"
            "pinned fork:       $(if ($pin) { "$($pin.source) $($pin.tag)" } else { 'none (default/prebuilt.json "glazewm-fork")' })"
            "installed fork:    $(if ($f) { "$(Split-Path $f.exe), $($f.installed)" } else { 'not installed (winarchy glazewm fork)' })"
            $r = Get-GlazeWmProcess | Select-Object -First 1
            "running GlazeWM:   $(if ($r) { Get-GlazeWMPath $r (Get-Paths) } else { 'not running' })"
        }
    }
}

# The official GlazeWM runs with UI access, so its path can't be read from a normal
# process (Path comes back empty); our own build always can be.
function Get-GlazeWMPath($proc, $p) {
    if ($proc.Path) { $proc.Path } else { $p.glazewmOfficial }
}

# Restart GlazeWM when the running one isn't the selected build. wm-exit restores every
# window (hidden workspaces included) before the other build takes over, and the new one
# gets each window back on the workspace it was on (Restore-GlazeLayout). -NoRestart (the
# install's apply): with none running, leave the start to Start-Everything, once.
function Switch-GlazeWM($p, [switch]$NoRestart) {
    $want = $p.glazewm
    if (-not $want) { return }
    $running = @(Get-GlazeWmProcess)      # the WM only: the auto-tiling watcher keeps a CLI alive too
    if (-not $running -and ($NoRestart -or (Test-GlazeWmMutex))) { return }
    if ($running.Count -eq 1 -and (Get-GlazeWMPath $running[0] $p) -eq $want) { return }
    Write-Utf8 $SwitchFlag (Get-Date).ToString('s')
    $layout = $null
    foreach ($r in $running) {
        $cli = Join-Path (Split-Path (Get-GlazeWMPath $r $p)) 'cli\glazewm.exe'
        if (Test-Path $cli) {
            if (-not $layout) { $layout = Get-GlazeLayout $cli }
            & $cli command wm-exit 2>$null | Out-Null
        }
        if (-not $r.WaitForExit(10000)) { throw 'GlazeWM did not exit. Leaving the running manager in place.' }
    }
    Start-Sleep -Milliseconds 500
    Start-GlazeWM $want
    if ($layout) {
        try { Restore-GlazeLayout (Join-Path (Split-Path $want) 'cli\glazewm.exe') $layout }
        catch { Log "GlazeWM layout not restored: $($_.Exception.Message)" }
    }
    Log "GlazeWM switched to $want"
}

# The windows under a workspace's container tree, in tiling order.
function Get-GlazeLayoutWindows($node, [string]$workspace) {
    foreach ($c in @($node.children)) {
        if ($c.type -eq 'window') { [pscustomobject]@{ handle = [long]$c.handle; id = $c.id; workspace = $workspace; state = $c.state.type } }
        elseif ($c.children) { Get-GlazeLayoutWindows $c $workspace }
    }
}

# Where each window is, by its handle: the one thing a freshly started GlazeWM shares with
# the one before it (container ids are new). Started afresh, GlazeWM puts every window,
# hidden workspaces' too, on the workspace its monitor shows. $null: GlazeWM did not answer.
function Get-GlazeLayout([string]$cli) {
    $reply = try { & $cli query workspaces 2>$null | ConvertFrom-Json } catch { $null }
    if (-not $reply.success) { return $null }
    $ws = @($reply.data.workspaces)
    $focused = try { (& $cli query focused 2>$null | ConvertFrom-Json).data.focused } catch { $null }
    [pscustomobject]@{
        windows          = @(foreach ($w in $ws) { Get-GlazeLayoutWindows $w $w.name })
        displayed        = @($ws | Where-Object isDisplayed | ForEach-Object name)
        focusedWorkspace = @($ws | Where-Object hasFocus | ForEach-Object name)[0]
        focusedHandle    = $(if ($focused.type -eq 'window') { [long]$focused.handle })
    }
}

# Native calls for Restore-GlazeLayout: is a window cloaked by the shell, and uncloak it the
# way GlazeWM's own 'cloak' hide method does (IApplicationView::SetCloak(1, 0), the shell's
# undocumented interfaces as wm-platform's com.rs declares them), on an STA thread as the
# shell's objects need.
function Initialize-ShellCloak {
    if ('Winarchy.ShellCloak' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Threading;
namespace Winarchy {
    [ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellServiceProvider {
        [PreserveSig] int QueryService(ref Guid service, ref Guid riid, [MarshalAs(UnmanagedType.IUnknown)] out object obj);
    }
    [ComImport, Guid("1841C6D7-4F9D-42C0-AF41-8747538F10E5"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IApplicationViewCollection {
        void M1(); void M2(); void M3();
        [PreserveSig] int GetViewForHwnd(IntPtr hwnd, out IApplicationView view);
    }
    [ComImport, Guid("372E1D3B-38D3-42E4-A15B-8AB2B178F513"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IApplicationView {
        void M1(); void M2(); void M3(); void M4(); void M5(); void M6(); void M7(); void M8(); void M9();
        [PreserveSig] int SetCloak(uint cloakType, int cloakFlag);
    }
    public static class ShellCloak {
        [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd, int attribute, out int value, int size);
        [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hwnd);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
        // Shown (WS_VISIBLE) but cloaked by the shell (DWMWA_CLOAKED 14, DWM_CLOAKED_SHELL 2):
        // how GlazeWM leaves a window on a workspace it hides.
        public static bool IsShellCloaked(IntPtr hwnd) {
            int v;
            return IsWindow(hwnd) && IsWindowVisible(hwnd) && DwmGetWindowAttribute(hwnd, 14, out v, 4) == 0 && (v & 2) != 0;
        }
        // 0 on success, else the HRESULT.
        public static int Uncloak(IntPtr hwnd) {
            int hr = unchecked((int)0x80004005);
            var t = new Thread(() => {
                try {
                    var shell = (IShellServiceProvider)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2F03A33-21F5-47FA-B4BB-156362A2F239")));
                    Guid iid = typeof(IApplicationViewCollection).GUID;
                    object views;
                    hr = shell.QueryService(ref iid, ref iid, out views);
                    if (hr != 0) return;
                    IApplicationView view;
                    hr = ((IApplicationViewCollection)views).GetViewForHwnd(hwnd, out view);
                    if (hr != 0) return;
                    hr = view.SetCloak(1, 0);
                } catch (Exception e) { hr = e.HResult; }
            });
            t.SetApartmentState(ApartmentState.STA);
            t.Start();
            t.Join(5000);
            return hr;
        }
    }
}
'@
}

# The windows the GlazeWM before managed that the new one left out because they are still
# cloaked: the one before hid them (a hidden workspace) and its exit did not show them
# again. Only those: visible, shell-cloaked, and missing from the new GlazeWM. Uncloaked,
# the new GlazeWM takes them on (EVENT_OBJECT_UNCLOAKED). $true when there were any.
function Show-OrphanedWindows($layout, $now) {
    $known = [Collections.Generic.HashSet[long]]::new()
    foreach ($w in $now.windows) { [void]$known.Add($w.handle) }
    $orphans = @($layout.windows | Where-Object { -not $known.Contains($_.handle) })
    if (-not $orphans) { return $false }
    Initialize-ShellCloak
    $shown = $false
    foreach ($w in $orphans) {
        if (-not [Winarchy.ShellCloak]::IsShellCloaked([IntPtr]$w.handle)) { continue }
        $hr = [Winarchy.ShellCloak]::Uncloak([IntPtr]$w.handle)
        Log ("GlazeWM switch: window {0} was left cloaked: {1}" -f $w.handle, $(if ($hr -eq 0) { 'shown again' } else { 'could not show it (0x{0:X8})' -f $hr }))
        if ($hr -eq 0) { $shown = $true }
    }
    $shown
}

# Puts a GlazeWM just started back the way $layout (Get-GlazeLayout) found the one before:
# each window on its workspace, tiling or floating as it was, each monitor showing the
# workspace it showed, and the focus where it was. Inside a workspace the windows keep
# their order, but the splits are GlazeWM's default again.
function Restore-GlazeLayout([string]$cli, $layout) {
    $now = $null
    for ($i = 0; $i -lt 50 -and -not $now; $i++) {
        if (-not ($now = Get-GlazeLayout $cli)) { Start-Sleep -Milliseconds 200 }
    }
    if (-not $now) { Log 'GlazeWM layout: the new GlazeWM did not answer; windows stay where it put them'; return }
    if (Show-OrphanedWindows $layout $now) {
        Start-Sleep -Milliseconds 500
        $now = Get-GlazeLayout $cli
        if (-not $now) { return }
    }
    $cur = @{}
    foreach ($w in $now.windows) { $cur[$w.handle] = $w }
    $moved = 0
    foreach ($old in $layout.windows) {
        if (-not ($w = $cur[[long]$old.handle])) { continue }
        if ($w.workspace -ne $old.workspace) {
            & $cli command --id $w.id move --workspace $old.workspace 2>$null | Out-Null
            $moved++
        }
        if ($old.state -eq 'floating' -and $w.state -eq 'tiling') { & $cli command --id $w.id set-floating 2>$null | Out-Null }
        elseif ($old.state -eq 'tiling' -and $w.state -eq 'floating') { & $cli command --id $w.id set-tiling 2>$null | Out-Null }
    }
    # Each focus shows a workspace on its own monitor; the focused one goes last.
    $shown = @($now.displayed)
    foreach ($name in @($layout.displayed | Where-Object { $_ -ne $layout.focusedWorkspace }) + @($layout.focusedWorkspace)) {
        if (-not $name -or ($shown -contains $name -and $name -ne $layout.focusedWorkspace)) { continue }
        & $cli command focus --workspace $name 2>$null | Out-Null
    }
    if ($layout.focusedHandle -and ($f = $cur[[long]$layout.focusedHandle])) { & $cli command focus --container-id $f.id 2>$null | Out-Null }
    Log "GlazeWM layout restored: $moved of $(@($layout.windows).Count) window(s) moved back to their workspace"
}

function Set-Animations([bool]$on) {
    Set-ConfigValue 'animations.enabled' $on
}

function Invoke-Animations([string]$action) {
    switch ($action) {
        'build' { Invoke-AnimationBuild; Request-AnimationExclusion; Write-Host 'Turn them on with: winarchy animations on' }
        # Toggle > Window Animations while the build is missing (never built, or Defender took it).
        'setup' { Invoke-AnimationSetup }
        'allow' {
            Add-AnimationExclusion
            if (-not (Get-AnimationBuild)) { Restore-AnimationFiles; Log 'animation build restored' }
            Use-Lock { Invoke-Apply }
        }
        'on' {
            if (-not (Get-AnimationBuild)) { throw 'not built yet: winarchy animations build (about 10 minutes)' }
            Set-Animations $true; Use-Lock { Invoke-Apply }
        }
        'off' { Set-Animations $false; Use-Lock { Invoke-Apply } }
        'toggle' { Invoke-Animations $(if ((Get-Config).animations.enabled) { 'off' } else { 'on' }) }
        default {
            $b = Get-AnimationBuild
            "window animations: $(if ((Get-Config).animations.enabled -and $b) { 'on' } else { 'off' })"
            "animation build:   $(if ($b) { "$($b.commit.Substring(0, 12)), built $($b.built)" } elseif (Get-AnimationQuarantine) { 'removed by Windows Defender (winarchy animations allow)' } else { 'not built (winarchy animations build)' })"
            $r = Get-GlazeWmProcess | Select-Object -First 1
            "running GlazeWM:   $(if ($r) { Get-GlazeWMPath $r (Get-Paths) } else { 'not running' })"
        }
    }
}

# The `animations:` block for GlazeWM's config (only the animation build reads it; the
# official GlazeWM ignores unknown keys). Omarchy's timing, from default/hypr/looknfeel.lua:
# windows 3.79 easeOutQuint, windowsIn 4.1 popin 87%, windowsOut 1.49 linear, workspaces off.
# No opacity fades: the build fades by changing the real window's transparency, and an
# interrupted fade left windows (Windows Terminal) almost invisible.
function ConvertTo-AnimationsYaml($cfg) {
    $a = $cfg.animations
    if (-not $a.enabled -or -not (Get-AnimationBuild)) { return '# Window animations: off (turn on with: winarchy animations on)' }
    $ease = 'cubic_bezier(0.23, 1, 0.32, 1)'
    $ws = if ($a.workspaceSwitch) { 'true' } else { 'false' }
    @"
# Window animations (experimental build of glzr-io/glazewm#1392), Omarchy's timing.
animations:
  window_move:
    enabled: true
    duration_ms: $([int]$a.moveMs)
    easing: '$ease'
    threshold_px: 10
  window_resize:
    enabled: true
    duration_ms: $([int]$a.moveMs)
    easing: '$ease'
    threshold_px: 10
  window_open:
    enabled: true
    duration_ms: $([int]$a.openMs)
    easing: '$ease'
    style: 'zoom'
    opacity_from: 1.0
  window_close:
    enabled: true
    duration_ms: $([int]$a.closeMs)
    easing: 'linear'
    style: 'zoom'
    opacity_to: 1.0
  workspace_switch:
    enabled: $ws
    duration_ms: 250
    easing: 'ease_out_cubic'
    style: 'slide'
"@
}
