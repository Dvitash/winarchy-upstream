# Changelog

## Unreleased

- Fixed: an app started with a launch key (`Super + Shift + Return` for the browser, `Super + Return`…) could open on another monitor and jump to the one under the mouse half a second later. GlazeWM opens new windows on its focused monitor, which stays behind when you point at an empty desktop or the bar. The keys now focus the monitor you're working on first, so the window opens there.
- Fixed: the top bar flashed when switching from a fullscreen app to a regular workspace.
- Fixed: the first `Super + Space` on a monitor after logging in, playing a game or a display change took about half a second, because it had to start the menu's window. Every monitor now keeps a loaded, hidden menu ready, so the first open is as quick as the rest.
- Fixed: `Super + 1..5` switched workspaces on the last monitor that had a focused window, not the one you were pointing at, so over an empty desktop the keys seemed to do nothing. They now act on the monitor under the mouse. `Super + F1..F10` picks its fullscreen slot the same way.
- Fixed: a workspace holding only a windowed game (Roblox, say) showed as empty on the bar. GlazeWM leaves games alone, so it never listed them; the bar now marks a game's workspace as occupied.
- Your own bar modules: a JavaScript module in `%USERPROFILE%\.glzr\zebar\omarchy\user.js` (beside `user.css`) is loaded by the bar and can add icons to it. It is never overwritten, and saving it reloads the bar.

## 0.1.57 — 2026-10-07

- Fixed: the ready-made window-animation build failed to download ("the file contains a virus or potentially unwanted software") and was compiled instead, even right after Defender was told to leave it alone. The zip was unpacked into a temporary folder first, which the exclusion doesn't cover. Its files now go straight from the zip into the excluded paths.
- Fixed: reinstalling with your settings kept, Defender removed the window-animation build before the install had set its exclusion again (uninstall takes it out). The install now starts the normal GlazeWM and asks at the end to turn animations back on, exclusion first.
- Changed: building the window-animation GlazeWM shows one progress bar instead of screens of Rust output; the full output goes to `logs\glazewm-build.log` and its last lines are shown when the build fails. A Rust toolchain already installed is used as it is (updated only if it can't build), so nightly is no longer re-downloaded on every build.

## 0.1.55 — 2026-10-05

- Fixed: apps that remember a full-screen size (Chrome, Explorer, Settings…) opened over the whole monitor, behind the top bar, instead of tiling. With the taskbar hidden they save that size, and GlazeWM took it for fullscreen. A new window with an ordinary resizable frame is now tiled; real fullscreen (borderless: videos, F11, game launchers) is left as it is. A maximized window that GlazeWM leaves untiled is restored and moved below the bar.
- Fixed: after a window closed, the next one could open below the others instead of beside them. GlazeWM hands the workspace the direction of the dwindle split that was left, so it stayed stacked. A workspace with one window or none now goes back to side by side (stacked on a portrait monitor).
- Fixed: `Ctrl + V` didn't paste a picture into Windows Terminal (Claude Code and other CLIs), only `Ctrl + Shift + V` did. A copied picture or file now goes through Terminal's paste on `Ctrl + V` too, as a file path; text still pastes as before.
- Pointing at another monitor now focuses it even where there is no window under the pointer (an empty workspace, the bar, a gap), as in Hyprland. New windows open on that monitor. New windows also land on the monitor you're working on more reliably: the check that skipped "already there" windows looked at where the window was for a moment, not where GlazeWM was putting it.

## 0.1.53 — 2026-10-05

- Fixed: after `winarchy uninstall`, Winarchy could start again at the next login, with the taskbar's tray left half restored. Uninstall undoes what the backup journal recorded, and the journal that recorded the install had been marked as undone without being undone (by a run of Winarchy's own test suite, which reached the real `~/.winarchy/backup`). The uninstall then replayed only a later journal, which had none of the login entries. Uninstall now replays every journal not undone yet, then removes whatever would still start Winarchy at login: Startup shortcuts and Run values pointing into Winarchy's folders, its admin tasks and its PATH entry. It shows the taskbar again when no journal recorded it, and reports anything still left instead of saying "Done.". The tests can no longer reach the real journal.

## 0.1.51 — 2026-10-03

- Fixed: prompts in Herdr and in terminals opened with Winarchy's keys could lose all their colours, leaving oh-my-posh's and starship's Nerd Font caps as stray outlines. When Winarchy was installed, updated or applied from a Claude Code session, the key daemon, bar and window manager inherited that session's `NO_COLOR=1` and passed it to everything they started, and a `claude` started there took itself for part of that session. Winarchy and its key daemon now drop those variables before starting anything. A `NO_COLOR` you set yourself is kept.

## 0.1.48 — 2026-10-03

- Fixed: switching themes could open a full-screen "Hmmm… can't reach this page, 127.0.0.1 refused to connect" page instead of the menu, and the bar could disappear after it. Zebar serves the bar, menu and panels from a small web server on 127.0.0.1:6124. When `winarchy update`/`apply` restarted Zebar while you opened the menu, the new Zebar could start before the old one let go of that port, and it then ran without its server. Restarts now wait for the port to be free, and Winarchy restarts a Zebar that has no server within about 10 seconds.

## 0.1.45 — 2026-10-03

- Gamers first: the install now sets up the admin game helper by itself (one admin prompt, in a new _Gaming_ step) instead of leaving it to `winarchy game-setup`. Most games run as administrator, and without the helper Winarchy couldn't close them, minimize one when you switch workspace or bring it back when you return. `winarchy update` keeps the helper up to date and sets it up once on a PC installed before this. `"gameHelper": false` in your settings, or `winarchy game-setup remove`, keeps it off. Game mode, minimize blocking and the bar's gamepad icon were already on by default and still are.

## 0.1.42 — 2026-10-03

- Fixed: the top bar could vanish and stay gone. Zebar draws it in a WebView2 page, and when that page's process stopped (a graphics driver reset, a crash), Zebar kept running with empty, see-through bar windows, which nothing noticed. Winarchy now checks the page itself and restarts Zebar within about 15 seconds.
- Fixed: the bar hid when nothing was fullscreen. A maximized window, "Full width" (`Super + Alt + F`), the background change animation, a window on another workspace, and Start, Search or Alt+Tab no longer hide it. Only fullscreen windows and games do.
- Fixed: a monitor waking up or a display change no longer closes and reopens the bar. Zebar already follows the new layout, and the two together could leave a monitor without a bar. Winarchy still reopens a bar that is missing or out of place. The bar is also repaired while Windows reports an app as "busy", which with the taskbar hidden could last indefinitely.
- Changing the text size no longer restarts the bar (and Winarchy's keys) when the bar has to grow: the bar is resized where it is, and stays up.
- Tokyo Night opens on Omarchy's own "quattro" background until you pick another. `defaultBackgrounds` in your settings sets the one any theme opens on (see [dotfiles](manual/31-dotfiles.md)).

## 0.1.41 — 2026-10-03

- The bar no longer has a globe next to the clock. Released Omarchy has none: the world clock opens from a middle click on the clock, `Super + Ctrl + Alt + E` or _Trigger > World Clock_.

## 0.1.40 — 2026-10-03

- Fixed: an uninstall could leave one of Winarchy's backgrounds on the lock screen. Windows keeps its own copy of the picture, so it stayed even after `-Purge`. The uninstall now puts back your own lock screen picture, or Windows' default when that one is gone or was Winarchy's. It checks what Windows actually shows afterwards, and says so if a Winarchy picture is still there instead of ending with "Done.". A reinstall after such an uninstall no longer records Winarchy's picture as the one to go back to.

## 0.1.39 — 2026-10-03

- The bar's weather shows just an icon for the sky outside (sun, clouds, rain, snow, storm). Click it for the temperature, feels like and wind.

## 0.1.37 — 2026-10-03

- Fixed: an app installer asking for admin permission from behind the terminal (GlazeWM's does) left its UAC prompt parked on the taskbar, and the install looked stuck. The install now rings the bell, says Windows is asking, and brings the prompt up; if it can't, it says to click the flashing shield on the taskbar.

## 0.1.36 — 2026-10-03

- Fixed: with _Run this profile as Administrator_ on in Windows Terminal, every window Winarchy opened (Sign in, Install, Doctor, Update, Herdr, Neovim, terminal apps) asked for UAC, then failed with `0x80070002 ... The system cannot find the file specified`. They now open on Winarchy's own hidden _Omarchy Shell_ profile, which never runs elevated. On a PC where Terminal has never been opened, Winarchy now writes its settings instead of skipping its profiles, and sets the Nerd Font as Terminal's font when none is set.
- Fixed: a reinstall could show GlazeWM's "Another instance of the application is already running". GlazeWM is now started once, at the end of the install, and nothing starts a second one while the first is still starting.
- Coding agents on a fresh PC. Claude Code and Codex install with winget, so _Install > AI Agents_ no longer needs Node.js first (npm stays the fallback). _Sign in_ finds an agent installed after the bar started. Agent windows open in your home folder, not in Winarchy's own code folder, and the agent key says so when the agent can't start.
- Sturdier installs:
  - **Elevated windows.** The install refuses to run as administrator (or as SYSTEM), since everything it starts would run elevated. `WINARCHY_ALLOW_ELEVATED=1` overrides it.
  - **PATH.** Winarchy, the menu and the always-running script pick up what an install just added to PATH, so new tools work without signing out. Changes to your PATH keep `%USERPROFILE%`-style entries as they were written.
  - **Downloads and settings.** A failed Nerd Font download no longer stops the install; it's listed under _Needs attention_ instead. An install stopped halfway is no longer mistaken for a restore the next time.
  - **User names and paths.** Python is found when your user name has accents. Paths with an apostrophe (`O'Brien`) work for auto-tiling, the agent profile and Herdr. The Herdr editor pane works with an editor installed under `Program Files`, and `hds` finds OpenCode installed since the shell started.
- Reinstalls and updates:
  - **Your own changes.** Edits in Winarchy's code folder are kept in a git stash, and named, instead of stopping the update.
  - **Commits of your own.** A copy with its own commits stops with the commands to keep them, instead of quietly installing the old version.
  - **Leftovers and old tools.** A folder left behind by an uninstall no longer breaks the reinstall. `WINARCHY_REF` switches an existing copy to that branch. The installer needs winget 1.4 and PowerShell 7.2 or newer, and upgrades an older PowerShell 7.
  - **Zip installs.** An install from the zip (a PC without git) now updates too, and becomes a git checkout once git is installed.
- After _Install_ or _Remove_ in the menu, Winarchy picks up the change at once: VS Code, Neovim, Claude Code, btop, Herdr and Terminal get the current theme, and the editor, btop and Herdr keys find the new app. Flow Launcher gets its theme on a fresh PC. _Trigger > Share_ installs LocalSend in a terminal you can follow, then opens it.
- `winarchy doctor` says when Terminal runs profiles as administrator and how to turn that off. It also checks Winarchy's Terminal profiles and the app paths the menu uses, and notices a second GlazeWM. It shows whether Winarchy's code has edits or commits of its own.

## 0.1.33 — 2026-09-30

- Fix screensaver triggering UAC prompts and appearing windowed: explicitly set `elevate = $false` on `Omarchy Screensaver`, `Omarchy About`, and `Omarchy Agent` Windows Terminal profiles so the screensaver launches unelevated and full screen without security dialogs.
- Lock screen and wallpaper restoration on uninstall: properly resolve Windows 11 lock screen image paths using WinRT, provide robust fallbacks to default Windows system assets (`img100.jpg` / `img0.jpg`), and actively restore default assets if current wallpaper or lockscreen still point to winarchy.
- Antigravity CLI (`agy`) usage collector for the status bar agent panel. Antigravity CLI now displays in the Zebar status bar agent menu with today's prompts and tokens, 7-day activity graph, model tier, and "Make default" controls.

## 0.1.31 — 2026-09-29

- Several Claude Code and Codex accounts, as in Omarchy's upcoming account switching. Press `+` in the agents panel to add one: it signs in in a private browser window, and your existing sign-in stays the Main account. Each account shows its own limits, with _Use_ to switch. New agent windows, Herdr panes and `claude` or `codex` typed in PowerShell then use it. _Autoswitch_ (off by default) moves to the account with the most left when one reaches 95%. Conversations, skills and settings stay shared. `winarchy agent-account` manages them from a terminal. Codex also shows its free limit resets.
- Agents panel fixes. Keyboard focus and an open tooltip no longer vanish every 30 seconds. The panel follows the Display panel's text size. A wide tooltip no longer scrolls the card sideways or goes off its edge. Pressing refresh twice runs one refresh, and long names no longer wrap. The agents icon now shows once Claude Code or Codex is installed, before any usage, so a new install can sign in from it.
- Snappier everywhere:
  - **Menus and panels.** The bar's panels (audio, network, Bluetooth, display, Tailscale, power, agent usage, calendar, world clock) stay loaded after you close them, as the Omarchy menu does, so opening one again is instant instead of starting a new window. `Super + Space` and the other menu keys show the menu without starting a helper process. The menu no longer reloads the theme's stylesheets on every open.
  - **The bar.** It picks up a theme, font or indicator change within half a second (it could take 2), and stay-awake, night light and do-not-disturb flip the moment you click them. It redraws only what changed.
  - **Hotkeys.** They no longer stall now and then: the always-running script stopped making slow Windows (WMI) queries every second or two to check on GlazeWM, the auto-tiler and the network. Super releases and window moves skip AutoHotkey's built-in delays.
  - **Panel actions.** Audio sliders, the app mixer and `Shift + Mute` respond faster: the audio code is compiled once instead of on every call, and bar actions load only the parts of Winarchy they need. The network panel pings the router and the internet at once, and open panels stop polling in the background once they are closed.

## 0.1.29 — 2026-09-29

- The bar's agent panel follows Omarchy's new agents panel. It shows every subscription at once, with tokens today across all of them. Each limit has a meter and the time left until it resets. _Use_ switches the default agent, and _Sign in_ fixes an expired Claude Code sign-in. Three _Make something_ tiles, _Theme_, _Plugin_ and _App_, start your default agent to build one with you (`winarchy agent-make`). A plugin is a Zebar widget pack of your own, and it now follows theme and font changes. Tokens by day and by model are one click away on each subscription. Prompts sent to an agent (`winarchy agent -Prompt`) now reach it exactly as written, even with quotes or `$` in them.
- Claude Code is the default coding agent once it's installed, so the agent key, the Herdr layouts and the new tiles work without picking one first. Choosing another under _Setup > Defaults > Agent_ (or `winarchy default-agent`) still replaces it.

## 0.1.28 — 2026-09-29

- Faster installs. The theme and background download (about 110 MB) now runs in the background while the apps install, thumbnails included, so the install no longer waits for it at the end.
- The screensaver's effects engine (ttfx) and the window-animation GlazeWM come ready-made from Winarchy's releases, pinned by hash, instead of being compiled on each PC. Window animations no longer need Rust, the Visual C++ build tools (several GB) and about 10 minutes of compiling: `winarchy animations setup` downloads them in seconds, and compiles only if that download fails. The GlazeWM build is GPL-3.0 and its complete source is published with it. PCs without Rust now get the screensaver effects too.
- Fixed: a plain bar (Zebar's own starter bar) could show instead of Winarchy's. Zebar puts it in when it starts and finds no settings, for example when it started before the install had written them. The install now writes Zebar's settings before Zebar is installed. `winarchy apply` removes the starter bar, Winarchy repairs it by itself within seconds when it shows up, and `winarchy doctor` checks for it.

## 0.1.26 — 2026-09-29

- New Windows Terminal tabs open PowerShell 7: install and apply make it Terminal's default profile when the default was still Windows PowerShell (or unset). A default you picked yourself stays, and uninstall puts the old one back unless you changed it since.
- Fewer install questions. The Windows taskbar is hidden without asking, and _Trigger > Toggle > Taskbar_ (`winarchy taskbar on|off|toggle`) brings it back, with the auto-hide it had before. Omarchy's themes and backgrounds (about 110 MB) download without asking; offline, `winarchy sync` fetches them later.
- `winarchy uninstall` no longer asks whether to keep your settings: they're kept, so a reinstall comes back as it was. `-Purge` deletes them along with the downloaded themes and backgrounds.
- The battery icon opens Omarchy Quattro's Power panel on a laptop (`Super + Ctrl + P`): the charge, battery size, charge cycles, time left or to full, the power draw, and Power-saver / Balanced / Performance (Windows' power modes). Right-click the icon, or _Toggle > Battery Percentage_, to show the percentage next to it. A desktop's `Super + Ctrl + P` still opens the Power menu.

## 0.1.23 — 2026-09-29

- The installer banner says a first install takes 2 minutes or less, depending on the connection.

## 0.1.22 — 2026-09-29

- The one-line unattended install (`WINARCHY_YES=1`) works again: the bootstrap passed `-Yes` to the installer one letter at a time, so it stopped with "A positional parameter cannot be found". An empty leftover `winarchy` folder no longer makes the bootstrap think a copy is already installed.
- `winarchy uninstall` removes apps that share a winget id (GlazeWM and Zebar) with `--all-versions`, and when a machine-wide app needs admin rights it retries once with a UAC prompt instead of failing quietly. A step that still fails is listed at the end instead of "Done.", a folder in use by another program no longer aborts `-Purge`, and the code folder's removal keeps trying for half a minute.

## 0.1.21 — 2026-09-29

- A new install hides the desktop icons (`hideDesktopIcons`, Explorer's "Show desktop icons" off). Existing installs keep theirs; setting it `false` or uninstalling puts back what the PC had.

## 0.1.19 — 2026-09-29

- Search the whole menu: typing in the Omarchy menu now finds everything under the menu you're in, not just the rows on screen. From the top, `clion` finds CLion in _Apps_, `tokyo` the theme, `docker` what _Install_ has; each result shows where it lives, and a closer match comes first. A confirmation such as _Undo Winarchy?_ still asks before its "Yes".
- Terminal apps show up in _Apps_ however they were installed: opening _Apps_ gives any installed one (lazygit, Cliamp, btop, ...) its Start entry, without waiting for an apply. _Install > TUI > Custom TUI_ adds any other terminal program by name and command (`winarchy tui-add`), as Omarchy's does, and _Remove > TUI_ takes it out again.

## 0.1.15 — 2026-09-29

- Omarchy's apps and keys. Omarchy's web apps with its URLs and keys: HEY (`Super + Shift + E`, a new email with `+ Alt`), HEY Calendar (`+ C`), ChatGPT (`+ A`), Grok (`+ Alt + A`), YouTube (`+ Y`), X (`+ X`, a new post with `+ Alt`), Google Photos (`+ P`), WhatsApp (`+ Alt + G`) and Google Messages (`+ Ctrl + G`), where the last three bring back the window already open. _Install > Web Apps_ puts any of them in Start with its own icon, along with Basecamp, Google Maps and Contacts, Zoom and Discord; they open in your Chromium browser's app mode, and uninstall asks about them with your other apps. _Install_ gains Desktop Apps (Obsidian, LibreOffice, Xournal++, Pinta, mpv, OBS, Kdenlive), TUI (lazydocker on `Super + Shift + D`, lazygit, Cliamp on `Super + Shift + Alt + M`, dua), Shell Tools (starship, zoxide, eza, fzf, bat, ripgrep, fd, jq, gh), Moonlight, yt-dlp and QuickLook. Terminal apps (lazygit, lazydocker, dua, Cliamp, btop, Herdr) get a Start entry when installed, so the menu's Apps list and Flow Launcher open them in the terminal; installs from before get theirs on the next apply. `winarchy shell on` adds Omarchy's shell setup to PowerShell (prompt, `z`, `l`/`lt`, `ff`, its short aliases) without shadowing anything PowerShell already has.
- Omarchy's own apps for Windows: Omawrite (`Super + Shift + W`), Omacalc (`Super + Ctrl + Q`), Omacut, Hype and Aether are built from their sources by a new workflow and installed from _Install > Omarchy Apps_ once published, pinned by hash. They follow the theme, which Winarchy now also writes where they read it.
- More of Omarchy's keys: reminders (`Super + Ctrl + R`, `+ Alt` to show, `+ Shift` to clear, with a bell and the time in the bar), share (`Super + Ctrl + S`), transcode (`Super + Ctrl + .`, now Omarchy's sizes and formats, copied to the clipboard), the agent (`Super + Shift + Ctrl + A`), Herdr's keys (`Super + Ctrl + K`), full screen desktop (`Super + Ctrl + Alt + F`), the laptop screen and mirroring (`Super + Ctrl + Delete`, `+ Alt`), 1% volume steps (`Alt + Volume`), next / previous track (`Alt + Play`, `Alt + Shift + Play`), the next playback device (`Shift + Mute`), and power modes (`Super + Ctrl + P`). The bar shows what's playing. `Super + Ctrl + D` opens the Display panel instead of Windows' settings.
- Omarchy's compose key and capture keys, for new installs: `CapsLock` then `m s` types 😄 (and the rest of Omarchy's emoji), `Space Space` an em dash, `Space n` / `Space e` your name and email; both Shift keys toggle Caps Lock. `Super + Print` is the color picker, `Super + Ctrl + Print` copies text, `Shift + Print` saves the whole screen. An install from before keeps its own layout and CapsLock (`captureKeys`, `compose`).
- Your own keys win. A key that an AutoHotkey script of yours in the Startup folder binds is left to it by every Winarchy key, old and new; `Super + K` marks those "(your script)", `winarchy doctor` lists them, and saving your script takes effect in seconds. Before, both fired, or whichever script started last.
- Fixed, for fresh installs: an unreachable esm.sh no longer stops the install before themes (the bar's Zebar client comes from jsDelivr instead, saved locally); a theme ships with the code, so declining or failing the download still themes everything; the first apply no longer fails before the themes folder exists, and the logo text arrives with the first sync; "Mine" backgrounds follow a Pictures folder OneDrive moved; a config.json copied in before install is kept and not asked again, and one that doesn't parse stops the install instead of being replaced; the default browser is read from where current Windows keeps it; the private-window switch follows `apps.browser`; a Store Python is used instead of installing another; the one-line installer turns a zip install into a git one once git is there, and finds PowerShell 7 wherever it installed. Web apps now open the site from the menu's Apps list, not a plain browser. `winarchy update` syncs themes with the new code. Codex usage no longer waits on a request newer Codex never answers (upstream #13733).

## 0.1.12 — 2026-09-29

- Omarchy parity pass. The bar goes transparent when you double-click empty space on it (also _Style > Menu Bar > Transparency_). The world clock (Omarchy's Elsewhen): middle-click the clock or `Super + Ctrl + Alt + E`, with your cities, their offsets and a strip of the day. _Update > Timezone_ is now a picker and _Update > Time_ syncs the clock. _Trigger_ gains World Clock, Reminder, Transcode, Share (LocalSend) and Speed Test; _Setup > Network > DNS_ switches DHCP/Cloudflare/Google/custom; _Install_ gains AI Agents (Claude Code, Codex, Copilot, OpenCode, Grok), ChatGPT, OpenClaw, a Browser group, Xbox, Ruby/Elixir/Zig/OCaml/Scala, LocalSend, FFmpeg and Web App; OpenClaw joins the default-agent list. The bar's network, audio and Bluetooth icons open Quattro-style panels: a speed test with download and upload dials, a DNS picker and the Wi-Fi list; a master slider, output picker, microphone and a slider per app; and the radio switch with your paired devices. Cards lose their glow, as in Omarchy. What Windows cannot do is in docs/parity.md.

## 0.1.8 — 2026-09-29

- The bar has Omarchy Quattro's Display panel. The monitor icon (next to audio) opens it: a brightness slider for the monitor you clicked on (a laptop screen, or an external monitor over DDC/CI), a text size from 9 to 20 px that sizes the bar, its panels and your terminals together (`winarchy text-size`), the monitor's Windows scale, and, with more than one monitor, a switch to turn each off or on (the last one stays on). Scrolling on the icon changes the brightness, with an OSD.
- Tailscale, as in Quattro: it isn't installed by default. The installer offers it (default no, never in an unattended install), and _Install > Service > Tailscale_ adds it later. Once it's installed its icon sits with the system icons: solid when connected, struck through when off, with a `!` when it needs a sign-in. Right-click turns it on or off. Its panel has an on/off switch, your connections, exit nodes (Mullvad's too), and the machines on your tailnet, with copy IP/name/DNS and Taildrop.

## 0.1.1 — 2026-09-28

- `winarchy uninstall` asks two questions before it changes anything: keep the apps you installed through Winarchy (the menu's Install section and Herdr: keep all, remove all, or choose each), and keep your settings (config.json, theme, background, font, your own templates and branding). Kept settings are applied again automatically the next time you install, and the questions you already answered aren't asked again; a reinstall also keeps your last theme instead of switching to Tokyo Night. `-Yes` keeps both without asking. What Winarchy runs on (GlazeWM, Flow Launcher, AutoHotkey, ...) is still removed unless `-KeepApps`.
- Screenshot auto-copy (`screenshotAutoCopy`) is now on by default: every new file in your Screenshots folder goes to the clipboard as an image, whatever made it, so a screenshot pastes straight into Claude Code and other terminal apps. Set it to `false` to turn it off.

- Fixed: after `winarchy uninstall`, windows that were open during it stayed without a minimize button. Uninstall's "graceful" close of winarchy.ahk (`CloseMainWindow`) never reached AutoHotkey's hidden window, so the daemon was force-stopped and its exit handlers (the ones that put the buttons back) never ran. It now sends AutoHotkey the same close its tray menu's Exit does, force-stops only if that times out, and afterwards gives back any button a force-stop or earlier crash left missing. It also gives back what GlazeWM never restores, even on a clean exit: title bars it hid, rounded corners it squared, and window borders in the theme's accent (a resized window flashed that blue). Also fixed: uninstall (and `winarchy game-setup remove`) left the admin game helper running - the elevated command's quotes didn't survive the trip through the UAC prompt - so it kept catching Super keys over admin windows. It now goes as an encoded command and is matched by its exe.
- Super+Space opens the Omarchy menu and Super+Alt+Space the app launcher (Winarchy swaps Omarchy's pair; with `takeOverWinSpace: false` the menu stays on Super+Alt+Space). Super+Ctrl+Return opens Herdr. The README, the Super+K list, the installer's prompts and docs/config.md now say so; they still described the old keys.
- Dependencies install themselves. `winarchy update` now installs anything the updated winarchy needs that the PC doesn't have yet - it runs in a fresh process after the pull, so a dependency new code brings in (Python, for the bar's agent usage) reaches PCs installed before it existed - and `winarchy doctor -Fix` installs anything that went missing before re-applying. Each step only installs what isn't there and records it first, so uninstall still removes only what winarchy added (a Python you already had is kept). `winarchy deps` runs it by hand. Herdr stays opt-in: it's an add-on, not a dependency.
- Windows no longer visibly minimize and pop back up. With `blockMinimize` on, windows with a standard title bar lose their minimize button as they open, so a minimize never starts; apps that draw their own title bar (Chrome, Electron, Store apps) are still caught and put back, now the moment the minimize lands instead of 50 ms later, and with Windows' minimize/maximize animation turned off that's a one-frame blink rather than the window shrinking away and growing back. Games, Playnite, dialogs and `minimizeAllowed` keep their button. Turning `blockMinimize` off (or uninstalling) puts the buttons and the animation setting back.
- Fixed: switching workspaces with a game open left the game in front and holding the focus - Super+2 changed the workspace *behind* it. GlazeWM ignores games (tiling one knocks it out of fullscreen), so it never hid them. winarchy now does: a game belongs to the workspace it was started on, leaving that workspace minimizes it and focuses the one you went to, and coming back brings the game back in front. Alt+Tab to a game, or the bar's gamepad icon, takes you to its workspace. Admin games go through the game helper: rerun `winarchy game-setup` once. Also fixed: Super+0 over an admin game went to a workspace "0" that doesn't exist (it's named 10).
- Fixed: games minimizing by themselves every so often mid-game (the bar shrinking and growing back as the display mode flipped), until you restored them by hand. A fullscreen game minimizes whenever something else takes the foreground, and nothing stopped background programs from doing that. Now a game that loses the foreground without you asking - no key, click or pad input just before - gets it straight back (admin games through the game helper: rerun `winarchy game-setup`), capped at 4 tries in 20 s so nothing can ping-pong with it. Every loss is logged (`game lost focus: <game> -> <program>`), so the culprit shows. The background refreshes (Bluetooth every 30 s, weather, agent usage, update check, sync, app icons) no longer start PowerShell while a game is in front, and GlazeWM's own `focus_follows_cursor` is off: winarchy's replacement already stood down for games, GlazeWM's didn't. `gameFocusGuard: false` turns the give-back off.
- Focus follows the mouse again, reliably. GlazeWM's own `focus_follows_cursor` stops following as soon as the pointer touches a window it doesn't manage (glzr-io/glazewm#1326) - which is the bar, Flow Launcher and the pickers, i.e. the whole top strip of every screen - and its cursor warps can re-steal focus (#760). Measured here: the pointer crossed five windows over 5.5 s without focus moving once. winarchy now focuses the window the pointer settles over, the same thing a click does. Only real movement moves focus (never while you type with the pointer parked elsewhere), it waits for the pointer to settle so sweeping the screen doesn't focus every window on the way, and it stands down during games/fullscreen and while Super is held. `focusFollowsCursor: false` turns it off.
- The auto-tiling watcher no longer stops silently. It was seen to disappear while GlazeWM kept running, after which new windows quietly went back to piling up side by side with nothing on screen to say why. winarchy.ahk now watches it the way it watches the bar and restarts it (backing off if it dies repeatedly), it holds a named mutex so GlazeWM's own start can't leave two running, and anything that ends it is written to the log.

- The menu installs software, like Omarchy Quattro's: new Install and Remove sections with AI, Gaming, Development, Editor, Terminal, Service and Windows groups, 45 packages on winget. Something you already have stays in the Install list, dim and ticked, instead of vanishing from the list it was installed from, so it still reads as a catalog of what's on offer; Remove only lists what is actually there. Installs run in a terminal so you can watch the download, and are recorded in the backup journal, so `winarchy uninstall` takes them out again (removing one from the menu drops that record, so it isn't removed twice). Presence comes from one read of Add/Remove Programs rather than `winget list`, which takes seconds and would stall the menu opening. `winarchy catalog`, `winarchy install-app <key>`, `winarchy remove-app <key>`. Anything installed this way also joins the bar's update count.
- Herdr, Omarchy Quattro's replacement for tmux, and the agent workflow built on it. `hdl <agent>` lays out your editor, the coding agent (30% on the right) and a terminal (15% along the bottom) in the current Herdr tab; `hds` a 2x2 of editor, diff, terminal and agent; `hdlm` one such tab per subfolder; `hsl <n> <command>` a grid of n panes all running it. They are PowerShell shortcuts in your profile (in a marked block, restored by uninstall) around `winarchy herdr layout|square|multi|swarm`. Herdr gets Omarchy's config - its tmux-shaped keys, prefix Ctrl+Space - with PowerShell 7 as its pane shell (it would otherwise start Windows PowerShell 5.1, which can't run winarchy), and is themed with everything else: Herdr's own built-in theme when one matches your Omarchy theme by name, otherwise your terminal's palette. Setup > Herdr Config gives you your own copy of the template, re-rendered and reloaded when you save it. Learn > Herdr keys lists the bindings Herdr actually loaded. Herdr has no winget package, so install asks before running herdr.dev's own installer (Install > Terminal > Herdr adds it later), `winarchy update` runs Herdr's own updater, and removing it undoes its PATH entry.
- Coding agents: Trigger > Agent starts the default one, and Setup > Default Agent chooses it (`winarchy agent`, `winarchy default-agent <name>`, `winarchy agent list`). Thirteen agents, each started with Omarchy's per-agent "don't stop to ask" flags. None is chosen for you. Agent windows open in a new 'Omarchy Agent' Windows Terminal profile with a fixed title, so a GlazeWM rule can single them out.
- AI agent usage in the bar, from Omarchy Quattro's agents widget: a robot icon for every coding subscription on the PC. Hover it for the plan, the rate limits and today's tokens; click it for a panel with a meter and reset time per limit, tokens by day for the last week, and tokens by model (h/l switch subscription, r refreshes). Right-click starts the default agent. Omarchy's own collectors do the counting, ported to Windows: Claude Code's transcripts and its authoritative 5-hour and weekly limits (from Anthropic's usage endpoint, with Claude Code's own sign-in), Codex's sessions and limits (from `codex app-server`), and Fireworks. Nothing names an agent - any collector in `lib/agents` is picked up - and the icon only appears once one has something to show, so a PC with no agent sees no change. Needs Python 3, which doctor checks for (and which is found past the Microsoft Store's `python` stub). `winarchy agent-usage`; config `agentUsage`.
- `menu.ahk open apps` opened the root menu instead of the Apps list: generated routes have to be named in menu.js, and that one wasn't.

- Fixed: closing a game could stop winarchy with "Item has no value" - a game window
  GlazeWM never reported (a hidden launcher window, or one closed before GlazeWM saw it)
  had no remembered home workspace to forget. Fixed too: the script refused to exit at
  all while `blockMinimize` was on, so a reload never took, `winarchy apply` could leave
  the old copy running beside the new one, and uninstall's graceful close (which shows
  the taskbars again) never ran.

- Fixed: with window animations on, workspace switching died whenever a game run as
  administrator - or any admin window - was in front. Super+1..0 and the other window keys
  are GlazeWM's own, and the animation build can't have the "UI access" the official build
  uses to see keys over admin windows (only a signed program under Program Files can). The
  admin game helper (`winarchy game-setup`) now carries those keys too: it passes the key
  on to winarchy.ahk as a number and never runs GlazeWM's tool itself, since that lives in
  your user folder. `winarchy doctor` says when the helper is needed. Re-run
  `winarchy game-setup` once to pick this up.
- Fixed: winarchy.ahk no longer dies on an unexpected error. Nothing caught them, so one
  bad window handle in any of its timers ended the script - and with it every winarchy
  key and the bar's screen space - until the next login. Errors are now written to the
  log (and shown by `winarchy doctor`) and only the one failed action is dropped. The
  admin game helper does the same, logging to its own admin-only folder.
- Fixed: GlazeWM was only restarted after a crash when the experimental animation build
  was the one running; the official build stayed down, taking tiling and every workspace
  key with it. Both are restarted now (backing off after repeated crashes).
- Fixed: every "is GlazeWM running?" check also counted its command-line tool, which has
  the same process name - and the auto-tiling watcher keeps one running all the time. So a
  crashed GlazeWM still looked alive: the taskbar never came back, nothing restarted it,
  and `winarchy doctor` reported it fine. The same miscount made `winarchy apply` fully
  restart GlazeWM for no reason (logged as "GlazeWM switched to" the build that was
  already running).

- Fixed: the screensaver stopped cycling effects and sat on the still logo. Any ttfx run
  shorter than two seconds counted as a crash, even one that ended perfectly well, and the
  random effects are often that quick (measured: a second at the short end, thirteen at the
  long end), so three brief ones in a row ended the cycle for the rest of the session. A
  failure is now what it was meant to be - ttfx exiting with an error, or quitting before it
  could draw a frame - and the log says which of the two it saw.

- Hyprland-style auto-tiling: new windows now dwindle-tile automatically (a background
  watcher wraps each new window that lands next to an existing one into its own
  perpendicular split, so windows spiral outward instead of piling into one flat row or
  column, which is what `winarchy`'s GlazeWM used to leave every new window doing). On by
  default; `winarchy autotile [on|off|toggle|status]`, config `autoTiling.enabled`.
  GlazeWM has no built-in dwindle layout, so this reacts to each window opening rather
  than predicting the split ahead of time - it can occasionally need a `Super+J` nudge to
  match exactly.

- Holding an arrow key in the menu now scrolls at the speed you hold it, with the highlight on
  the row you are actually on. The 260ms glide and the smooth scroll were restarted by every
  key repeat, so neither ever finished and the list trailed a dozen rows behind the selection;
  a repeat now moves instantly, once per frame, and the row colour snaps instead of fading.
  Single presses still animate. Moving the highlight also no longer touches every row in the
  list, which matters most on the 200-plus entries of the new Apps route.
- A new window opens on the monitor you are hovering, like Hyprland opens it on the focused one, instead of always on Windows' primary display. Windows has no notion of a focused monitor, so a window was born on the primary and GlazeWM tiled it into the workspace bound to *that* monitor; it is now re-homed to the workspace displayed under the cursor. Dialogs and popups still open next to the window that opened them, and games, fullscreen windows and windows GlazeWM ignores are left alone. `openOnHoveredMonitor: false` turns it off.
- Nothing minimizes any more (there's no taskbar to bring it back from): a window snaps back the instant it starts to minimize. Exceptions: games, Playnite/Steam Big Picture, dialogs/popups, and config `minimizeAllowed`. Super+M / Super+Home restores every minimized window regardless (also in the Toggle menu), and Windows' own Win+D (show desktop) does nothing while this is on. `blockMinimize: false` turns it off.
- Games are recognised more broadly: anything installed under Steam/Epic/Xbox/GOG/EA/Ubisoft's own folders, under config `gameDirs`, or started by Playnite - not only ones Windows' Game Bar already knew. Super+Ctrl+G marks the focused window by hand for anything still missed.
- Fixed: a game left open on another workspace after an Apollo/Sunshine streamed session ended (the virtual display it replaces your monitors with going away) could come back black once you switched to its workspace and back. The workspace/monitor repair, bar restart and re-tiling redraw that a display change triggers now wait for every open game to close, not just the one that was last in front (a fullscreen game auto-minimizing on losing focus used to end that wait early); the bar still comes back on your monitors promptly either way. Switching back to a game's own workspace also brings the game itself back to front.
- The menu's **Apps** now lists the apps you actually have installed, searchable, instead of only
  pressing Flow Launcher's hotkey and leaving you at an empty search box. It shows everything
  Windows lists in Start — desktop programs and Store apps alike — minus uninstallers, help files
  and pinned folders. The list is written by `winarchy apply`, refreshed in the background each
  time you open Apps (so installing something shows up without re-applying), and `winarchy apps`
  rebuilds and prints it. Flow Launcher is on Super+Alt+Space.
- Games no longer fight the desktop: GlazeWM doesn't tile games (the ones Windows' Game Bar knows, plus config `games`), the bar stays behind a fullscreen game, and display-mode changes, bar restarts and the screensaver wait until it closes (a game switching resolution used to loop with the bar: black screen, blinking bar). Gamepad input counts as activity for the screensaver. `gameMode: false` turns this off.
- Games: the bar hides on the game's monitor (a topmost bar blinked over exclusive-fullscreen games); games are recognised as soon as their window shows; a gamepad icon in the bar switches to or closes the running game, and Super+W / Super+Q close games too (twice: force-quit). See the README's Games section and Super+K.
- Super+Shift+Space (top bar off) now lasts until you turn the bar back on, across restarts; `winarchy bar on|off|toggle`.
- Holding Super no longer opens the Start menu on release.
- Games that run as administrator: Winarchy now recognises them, and `winarchy game-setup` (Setup → Admin Games, one admin prompt) adds a small admin helper so Super+W / the bar can close them (Super+W used to open Windows Widgets). Doctor tells you when it's needed.
- Called through the old `omarchy-win` folder (a shell started before the rename), winarchy pointed autostart and the running script there; it now always uses the real folder.
- Bar indicators work like Omarchy 4 (Quattro): the clock sits at the exact center, and active indicators sit to its left in the normal text color. Hovering the center reveals the others, dimmed, so one click turns them on: dictation, screen recording, night light, do not disturb, stay awake. The clock shows a pointer, and clicking it (or Super+Ctrl+Alt+D) opens Quattro's calendar under it: a month grid with ISO week numbers and the year's progress, stepped with the chevrons, scroll wheel or arrow keys.
- `winarchy apply` no longer leaves two copies of winarchy.ahk running when one was started through the old omarchy-win folder name.

## 0.1.0 (unreleased)

- First portable release: one-line install, backup journal + uninstall, doctor, config.json.
- Tiling (GlazeWM), Omarchy top bar and menus (Zebar), launcher (Flow), Super-key workflow (AutoHotkey).
- 22 Omarchy themes across bar, borders, Windows accent, Terminal, Flow, VS Code, Claude Code, Neovim, btop, Chrome/Brave (opt-in), wallpaper, lock screen.
- Background and theme pickers, font switcher, screensaver, nightlight, do not disturb, OCR, weather, update indicator, About (fastfetch), Activity (btop).
- Bar space kept free by GlazeWM's top gap on every monitor/DPI; bar above windows except fullscreen.
- The bar is started through AutoHotkey, so Zebar no longer logs into (and dies with) the Update/Doctor terminal.
- Animated pickers: a 3D cover-flow theme selector that previews each theme by morphing the whole menu into its colors, a wallpaper grid with a live blurred backdrop that stays up when you pick and opens into the new wallpaper with the same reveal as the desktop (one animation, no flash of the old wallpaper), gliding highlights, sliding sub-menus, a font picker drawn in each font, and a bar that fades between themes. Windows' "Animation effects" setting turns the motion off.
- Screensaver windows open visibly (they were started hidden and never closed); leftovers are cleaned up.
- Saved edits apply themselves: config.json, your GlazeWM template, your keybindings script, user.css.
- Menu actions report back (OSD); failures are logged and shown by doctor; long downloads run in a terminal.
- Omarchy v4 wallpaper reveal; experimental window animations (GlazeWM #1392 build, `winarchy animations`).
- Bar shield for admin (UAC) prompts that Windows parks in the (hidden) taskbar: click it to open the prompt.
- Renamed to Winarchy (`winarchy` CLI; `omarchy-win` still works as an alias).
