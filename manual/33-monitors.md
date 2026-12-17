# Monitors

Each monitor has five regular workspaces, numbered 1 through 5. With the default split, fullscreen apps and games get temporary workspaces on the same monitor, labeled `F1` through `F10`. Press `Super + F1` through `Super + F10` to switch to the matching workspace, or click its label on the bar. Unused slots stay closed. Winarchy blocks `F1` alone so it doesn't open Help. Leaving fullscreen returns the app to its original workspace. Maximized windows stay put.

`Super + 1..5` switches workspaces on the monitor under the mouse, even over an empty desktop. Add `Shift` to move the window and follow it, or `Shift + Alt` to send it without switching. `Ctrl + Alt + Tab` focuses the next monitor (add `Shift` for the previous one).

### Your own split

Set `"workspaces"` in your settings to a map of monitor position (1 is the leftmost) to workspace names, for example `{ "1": ["1", "2", "3"], "2": ["4", "5"] }`. See [dotfiles](31-dotfiles.md).

### Docking and undocking

When a monitor is added, the workspaces re-split across the monitors automatically. A monitor that sleeps or is unplugged keeps its workspaces: they wait on the other monitors and go back when it returns, because a sleeping monitor looks exactly like an unplugged one.

If you've removed a monitor for good, run `winarchy apply -MonitorsOnly -Resplit` to fit the split to the monitors connected now.

### New windows open where you are

Windows has no idea of a "focused monitor", so it opens every new window on the primary display. Winarchy moves it to the workspace shown under the mouse instead, the way Hyprland opens it on the focused monitor. Dialogs and popups stay with the window that opened them, and games and fullscreen windows are left where they are. `"openOnHoveredMonitor": false` turns this off.

### Scaling

The bar, the gaps and the pickers are all sized per monitor, so they line up on a 4K screen next to a 1080p one. Change a monitor's scaling from the Display panel (the monitor icon in the top bar), or in Windows' own display settings (_Setup > Monitors_ in the Omarchy menu opens them).

### Brightness, text size, turning a monitor off

The Display panel in the top bar also has each monitor's brightness, the text size, and, with more than one monitor, a switch for each one. See [the top bar](05-the-top-bar.md).
