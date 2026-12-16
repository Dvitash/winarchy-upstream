; The agent owns the terminal until the user exits it or closes it with Super+W.
ToggleAgentConsole() {
    static opening := false, previous := 0
    if opening
        return
    hwnd := AgentConsoleWindow()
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
            SetTitleMatchMode 3
            hwnd := WinWait("OMP Console ahk_exe WindowsTerminal.exe", , 10)
        } finally {
            opening := false
        }
        if !hwnd
            return Osd("Windows Terminal did not open the OMP console", 2500)
        DllCall("SetProp", "ptr", hwnd, "str", "WinarchyAgentConsole", "ptr", 1)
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

; The console's window, even while hidden. omp renames the window to its session's title
; (--suppressApplicationTitle doesn't stop it), so the console is tagged with a window
; property when it opens; the title only finds one that is not named yet (an older
; Winarchy opened it), which is then tagged. Window properties outlive a Winarchy reload.
AgentConsoleWindow() {
    DetectHiddenWindows true
    for hwnd in WinGetList("ahk_exe WindowsTerminal.exe")
        if IsAgentConsole(hwnd)
            return hwnd
    SetTitleMatchMode 3
    if hwnd := WinExist("OMP Console ahk_exe WindowsTerminal.exe")
        DllCall("SetProp", "ptr", hwnd, "str", "WinarchyAgentConsole", "ptr", 1)
    return hwnd
}

IsAgentConsole(hwnd) => !!DllCall("GetProp", "ptr", hwnd, "str", "WinarchyAgentConsole", "ptr")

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
