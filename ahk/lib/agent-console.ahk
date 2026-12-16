; Use a fixed tab title so a Winarchy reload can find an existing session, even
; while it's hidden. The agent owns the terminal until the user actually exits.
ToggleAgentConsole() {
    static opening := false, previous := 0
    if opening
        return
    SetTitleMatchMode 3
    DetectHiddenWindows true
    target := "OMP Console ahk_exe WindowsTerminal.exe"
    hwnd := WinExist(target)
    if hwnd && WinActive(hwnd) {
        AgentShade()
        WinHide(hwnd)
        if previous && DllCall("IsWindowVisible", "ptr", previous)
            try WinActivate(previous)
        return
    }
    previous := WinExist("A")
    PerMonitorDpi()
    mon := WorkingMonitor()
    if !hwnd {
        exe := EnvGet("LOCALAPPDATA") "\Programs\omp\omp.exe"
        if !FileExist(exe)
            return Osd("Install OMP before opening the console", 2500)
        opening := true
        try {
            dir := EnvGet("USERPROFILE") "\Work"
            DirCreate(dir)
            Run('wt.exe -w new --focus new-tab --title "OMP Console" --suppressApplicationTitle -d "' dir '" "' exe '"')
            hwnd := WinWait(target, , 10)
        } finally {
            opening := false
        }
        if !hwnd
            return Osd("Windows Terminal did not open the OMP console", 2500)
    }
    SetWinDelay -1
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    MonitorGet(mon, , &top)
    t := Max(t, top + Round(Integer(Env("barHeight", 26)) * MonitorDpi(mon) / 96))
    height := (b - t) // 2
    width := Min(r - l, 2 * height)
    if WinGetMinMax(hwnd)
        WinRestore(hwnd)
    WinMove(l + (r - l - width) // 2, t, width, height, hwnd)
    WinShow(hwnd)
    WinActivate(hwnd)
    if WinActive(hwnd) {
        AgentShade(hwnd, mon)
        WinSetAlwaysOnTop(true, hwnd)
    }
}

; Clear the dimmer on focus loss, close, or minimize. Never intercept a click
; meant for the workspace underneath the console.
AgentShade(hwnd := 0, mon := 0) {
    static shade := 0, console := 0
    SetTimer(CheckAgentFocus, 0)
    if shade {
        shade.Destroy()
        shade := 0
        if WinExist(console)
            WinSetAlwaysOnTop(false, console)
    }
    if !hwnd
        return
    console := hwnd
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    shade := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale", "OMP Shade")
    shade.BackColor := "000000"
    WinSetTransparent(153, shade.Hwnd)
    shade.Show(Format("NA x{} y{} w{} h{}", l, t, r - l, b - t))
    SetTimer(CheckAgentFocus, 150)

    CheckAgentFocus() {
        if !WinActive(console) {
            if WinExist(console)
                WinHide(console)
            AgentShade()
        }
    }
}
