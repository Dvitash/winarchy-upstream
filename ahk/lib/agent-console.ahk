; The OMP console: Omarchy's Quake console (default/hypr/qconsole.lua), a drop-down
; desktop over whatever workspace is showing. Super+` (or Super+Escape) drops it down and
; pulls it back up; clicking outside it pulls it up too. It opens on the OMP agent the first
; time. Anything opened while it is down (Super+Enter, the launcher) joins it, side by
; side. One window is a panel twice as wide as it is tall, half the screen high, centered
; under the bar; a second one gets the full width back. Super+Shift+` moves the focused
; window onto it, or a console window back to the workspace underneath.
;
; GlazeWM has no special workspaces, so the console's windows are taken from it (its
; `ignore` command) and laid out here. While the console is up they are parked off screen,
; never hidden: GlazeWM takes a window back under management every time it is shown, which
; tiled the console into the workspace the moment it dropped down. Each console window
; carries a window property with its place in the row, so a Winarchy reload finds them.

Console := {open: false, openedAt: 0, members: [], last: 0, previous: 0, mon: 0, pending: Map(), known: Map(), seq: 0, spawning: false}

ToggleAgentConsole(key) {
    if !Console.spawning {
        if Console.open
            ConsoleClose(true)
        else
            ConsoleOpen()
    }
    KeyWait(key)                            ; one toggle per press, not per keyboard repeat
}

ConsoleOpen() {
    ConsolePrune()
    fg := WinExist("A")
    if !ConsoleIndex(fg)
        Console.previous := fg
    ; Every window there is now: focus going to one of these pulls the console up, focus
    ; going to any other (opened since) takes that window in.
    Console.known := Map()
    for hwnd in WinGetList()
        Console.known[hwnd] := true
    PerMonitorDpi()
    Console.mon := WorkingMonitor()
    Console.open := true
    if !Console.members.Length && !ConsoleSpawnAgent() {
        Console.open := false
        return
    }
    ConsoleShade(true)
    ConsoleLayout()
    Console.openedAt := A_TickCount
    ConsoleFocusLast()
    SetTimer ConsoleWatch, 150
    SetTimer ConsoleReclaim, -10
}

; restore: give focus back to the window that had it before the console came down (the
; toggle key); not when focus already went somewhere else (a click outside).
ConsoleClose(restore) {
    SetWinDelay -1
    SetTimer ConsoleWatch, 0
    Console.open := false
    for hwnd in Console.members
        ConsolePark(hwnd)                    ; HWND_BOTTOM also clears topmost
    ConsoleShade(false)
    prev := Console.previous
    if restore && prev && !ConsoleIndex(prev) && DllCall("IsWindowVisible", "ptr", prev)
        try WinActivate(prev)
    if ConsoleIndex(WinExist("A"))           ; never leave focus on a parked window
        ConsoleFocusWorkspace()
}

; Starts the agent in a new Windows Terminal window and takes it into the console.
ConsoleSpawnAgent() {
    exe := EnvGet("LOCALAPPDATA") "\Programs\omp\omp.exe"
    if !FileExist(exe)
        return (Osd("Install OMP before opening the console", 2500), false)
    if Console.spawning
        return false
    Console.spawning := true
    try {
        dir := EnvGet("USERPROFILE") "\Work"
        DirCreate(dir)
        Run(ConsoleTerminalLine(true) ' -d "' dir '" "' exe '"')
        SetTitleMatchMode 3
        if hwnd := WinWait("OMP Console ahk_exe WindowsTerminal.exe", , 10)
            return ConsoleAttach(hwnd)
        return (Osd("Windows Terminal did not open the OMP console", 2500), false)
    } finally {
        Console.spawning := false
    }
}

; Takes a window into the console: out of GlazeWM's hands, then into the row (down) or
; parked (up). wait: how long GlazeWM may take to pick up a window that just appeared.
; tiledOnly: only a window GlazeWM would tile; one it leaves alone (Discord, ShareX and the
; other drop-downs in "ignoreWindows") showing itself is not opening on the console.
ConsoleAdopt(hwnd, wait := 1500, tiledOnly := false) {
    global GlazeCli
    if ConsoleIndex(hwnd)
        return true
    end := A_TickCount + wait
    taken := false
    loop {
        if info := GlazeWindowInfo(hwnd, GlazeQuery("windows")) {
            RunWait('"' GlazeCli '" command --id ' info.id ' ignore', , "Hide")
            taken := true
            break
        }
        if A_TickCount >= end
            break
        Sleep 100
    }
    if tiledOnly && !taken
        return false
    return ConsoleAttach(hwnd)
}

; Glaze queries yield to other hotkeys and timers. Check membership at insertion, too.
ConsoleAttach(hwnd) {
    if ConsoleIndex(hwnd)
        return true
    if !WinExist(hwnd)
        return false
    SetWinDelay -1
    DllCall("SetProp", "ptr", hwnd, "str", ConsoleProp, "ptr", ++Console.seq)
    Console.members.Push(hwnd)
    try {
        if WinGetMinMax(hwnd)
            WinRestore(hwnd)
    }
    if Console.open {
        if !Console.spawning {
            ConsoleLayout()
            Console.last := hwnd
            try WinActivate(hwnd)
        }
        return true
    }
    ; Moved there with the console up (Super+Shift+`): it stays up, like Omarchy's move
    ; without follow, and focus goes back to the workspace.
    wasActive := WinActive(hwnd)
    ConsolePark(hwnd)
    if wasActive
        ConsoleFocusWorkspace()
    return true
}

; Hands a console window back to GlazeWM, which tiles it into the workspace showing.
ConsoleRelease(hwnd) {
    if !(i := ConsoleIndex(hwnd))
        return
    Console.members.RemoveAt(i)
    DllCall("RemoveProp", "ptr", hwnd, "str", ConsoleProp, "ptr")
    if Console.last = hwnd
        Console.last := 0
    ConsoleClose(false)
    try {
        WinSetAlwaysOnTop(false, hwnd)
        if ConsoleTerminal(hwnd)
            WinSetTitle("Windows Terminal", hwnd)   ; clear the ignore title before GlazeWM sees it
        WinHide(hwnd)                        ; shown again, GlazeWM manages it anew
        WinShow(hwnd)
        WinActivate(hwnd)
    }
}

; Super+Shift+`: the focused window onto the console, or a console window back off it.
ConsoleMove() {
    fg := WinExist("A")
    if !fg
        return
    if ConsoleIndex(fg)
        return ConsoleRelease(fg)
    if FocusFollowEligible(fg)               ; not the desktop, the bar, a game or a fullscreen app
        ConsoleAdopt(fg)
}

; Mirrors qconsole.lua: half the work area under the bar, flush with its top; a single
; window is centered and twice as wide as it is tall, two or more share the full width.
ConsoleLayout() {
    PerMonitorDpi()
    mon := Console.mon
    if mon < 1 || mon > MonitorGetCount()
        mon := Console.mon := WorkingMonitor()
    MonitorGetWorkArea(mon, &l, &t, &r, &b)
    MonitorGet(mon, , &top)
    t := Max(t, top + Round(Integer(Env("barHeight", 26)) * MonitorDpi(mon) / 96))
    height := (b - t) // 2
    n := Console.members.Length
    width := n = 1 ? Min(r - l, 2 * height) : r - l
    x := l + (r - l - width) // 2
    SetWinDelay -1
    for i, hwnd in Console.members {
        left := x + (i - 1) * width // n
        ; Move and raise together. A parked terminal starts behind the workspace.
        DllCall("SetWindowPos", "ptr", hwnd, "ptr", -1, "int", left, "int", t
            , "int", x + i * width // n - left, "int", height, "uint", 0x10) ; HWND_TOPMOST, SWP_NOACTIVATE
    }
    ConsoleRaiseRow()
}

; Windows can accept the move but leave a background app below the shade.
; Give only those windows focus to promote them, then return to the selected pane.
ConsoleRaiseRow() {
    SetWinDelay -1
    selected := WinExist("A")
    for hwnd in Console.members {
        try {
            if !(WinGetExStyle(hwnd) & 0x8) { ; WS_EX_TOPMOST
                WinActivate(hwnd)
                WinSetAlwaysOnTop(true, hwnd)
            }
        }
    }
    if ConsoleIndex(selected) && !WinActive(selected)
        try WinActivate(selected)
}

; Off every screen, but still shown (see the top of this file), and at the bottom of the
; z-order, the last place Windows looks for a window to focus when one closes.
ConsolePark(hwnd) {
    DllCall("SetWindowPos", "ptr", hwnd, "ptr", 1, "int", -32000, "int", 0, "int", 0, "int", 0
        , "uint", 0x0011)                    ; HWND_BOTTOM; SWP_NOSIZE | SWP_NOACTIVATE
}

ConsoleShade(on) {
    static shade := 0
    if shade {
        shade.Destroy()
        shade := 0
    }
    if !on
        return
    MonitorGetWorkArea(Console.mon, &l, &t, &r, &b)
    ; Click-through (WS_EX_TRANSPARENT): a click on the dimmed workspace lands on the window
    ; under it, and that window taking focus is what pulls the console up.
    shade := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale", "OMP Shade")
    shade.BackColor := "000000"
    WinSetTransparent(153, shade.Hwnd)
    shade.Show(Format("NA x{} y{} w{} h{}", l, t, r - l, b - t))
}

; While the console is down: keeps track of its focused window, closes up the row when one
; of them closes, and pulls the console up once focus goes to anything outside it.
ConsoleWatch() {
    died := ConsolePrune()
    if !Console.members.Length
        return ConsoleClose(true)
    if died
        ConsoleLayout()
    fg := WinExist("A")
    if ConsoleIndex(fg) {
        Console.last := fg
        ; A focus switch can be refused until the console owns the foreground.
        if A_TickCount - Console.openedAt < 1000
            ConsoleRaiseRow()
        return
    }
    ; A console window closed and Windows handed focus to whatever was behind it.
    if died
        return ConsoleFocusLast()
    if !fg || Console.pending.Has(fg) || ConsoleKeepsFocus(fg)
        return
    ; Opened since the console came down: a new window can take focus before the shell
    ; hook reports it.
    if !Console.known.Has(fg)
        return ConsoleWindowCreated(fg)
    ; Just dropped down and focus didn't come along (Windows refused the switch): asked again.
    if A_TickCount - Console.openedAt < 1000
        return ConsoleFocusLast()
    ConsoleClose(false)
}

; Windows that may take focus without pulling the console up: the bar, the launcher and
; Winarchy's own menus and OSDs (they open over it), and dialogs of a console window.
ConsoleKeepsFocus(hwnd) {
    try {
        if WinGetPID(hwnd) = ProcessExist()
            return true
        if WinGetProcessName(hwnd) ~= "i)^(zebar|Flow\.Launcher|PickerHost|consent|ShareX|Superwhisper|AutoHotkey\w*)\.exe$"
            return true
        owner := DllCall("GetWindow", "ptr", hwnd, "uint", 4, "ptr")              ; GW_OWNER
        return owner && ConsoleIndex(DllCall("GetAncestor", "ptr", owner, "uint", 2, "ptr"))
    }
    return false
}

ConsoleTerminal(hwnd) {
    try return WinGetTitle(hwnd) = "OMP Console" && WinGetProcessName(hwnd) = "WindowsTerminal.exe"
    return false
}

ConsoleWindowCreated(hwnd) {
    ; The foreground watcher and shell hook can report the same window in either order.
    if Console.spawning || ConsoleIndex(hwnd) || Console.pending.Has(hwnd)
        return
    if !Console.open && !ConsoleTerminal(hwnd)
        return
    Console.pending[hwnd] := true
    SetTimer ConsoleTake.Bind(hwnd, 1), -1
}

ConsoleTake(hwnd, attempt) {
    ; The hook can beat the window's first show: looked at again for up to ~1.5 s.
    if DllCall("IsWindow", "ptr", hwnd) && !DllCall("IsWindowVisible", "ptr", hwnd) && attempt < 15
        return SetTimer(ConsoleTake.Bind(hwnd, attempt + 1), -100)
    try {
        if ConsoleTerminal(hwnd)
            return ConsoleAttach(hwnd)      ; ignored by GlazeWM, even if we just toggled closed
        eligible := false
        try eligible := Console.open && DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") = hwnd
            && IsRestorableWindow(hwnd) && !ConsoleKeepsFocus(hwnd) && !IsGame(hwnd)
        if eligible
            ConsoleAdopt(hwnd, 1500, true)
    } finally {
        Console.known[hwnd] := true
        Console.pending.Delete(hwnd)
    }
}

; From the foreground hook: a parked console window never keeps focus (Windows hands it
; focus when the window over it closes); it goes to the workspace instead.
ConsoleFocused(hwnd) {
    if !Console.open && ConsoleIndex(hwnd)
        SetTimer ConsoleFocusWorkspace, -1
}

ConsoleFocusLast() {
    hwnd := ConsoleIndex(Console.last) ? Console.last : Console.members[Console.members.Length]
    Console.last := hwnd
    SetWinDelay -1
    try WinActivate(hwnd)                   ; ConsoleWatch retries if the switch was refused
}

; Focus the top window on the screen, after the focused one was parked.
ConsoleFocusWorkspace() {
    if Console.open || !ConsoleIndex(WinExist("A"))
        return
    SetWinDelay -1
    for hwnd in WinGetList() {
        try {
            if !ConsoleIndex(hwnd) && FocusFollowEligible(hwnd) {
                WinActivate(hwnd)
                return
            }
        }
    }
}

ConsoleIndex(hwnd) {
    if hwnd
        for i, h in Console.members
            if h = hwnd
                return i
    return 0
}

; Drops console windows that closed; returns how many.
ConsolePrune() {
    n := 0
    i := Console.members.Length
    while i >= 1 {
        if !DllCall("IsWindow", "ptr", Console.members[i]) {
            Console.members.RemoveAt(i)
            n++
        }
        i--
    }
    return n
}

; GlazeWM manages every shown window when it (re)starts, parked console windows included:
; taken back from it, and the console laid out again if it is down.
ConsoleReclaim() {
    global GlazeCli
    if !Console.members.Length
        return
    json := GlazeQuery("windows")
    n := 0
    for hwnd in Console.members
        if info := GlazeWindowInfo(hwnd, json) {
            RunWait('"' GlazeCli '" command --id ' info.id ' ignore', , "Hide")
            n++
        }
    if !n
        return
    if Console.open
        ConsoleLayout()
    else
        for hwnd in Console.members
            ConsolePark(hwnd)
}

; After a Winarchy reload: the console windows from before, in their order. One an older
; Winarchy hid is shown again (and reclaimed): a hidden window can't be parked.
ConsoleInit() {
    DetectHiddenWindows true
    found := []
    for hwnd in WinGetList()
        if n := DllCall("GetProp", "ptr", hwnd, "str", ConsoleProp, "ptr")
            found.Push({hwnd: hwnd, n: n})
    DetectHiddenWindows false
    ; Insertion sort: a handful of windows at most.
    loop found.Length - 1 {
        j := A_Index + 1
        while j > 1 && found[j - 1].n > found[j].n {
            t := found[j], found[j] := found[j - 1], found[j - 1] := t
            j--
        }
    }
    for w in found {
        Console.members.Push(w.hwnd)
        Console.seq := Max(Console.seq, w.n)
        ConsolePark(w.hwnd)
        if !DllCall("IsWindowVisible", "ptr", w.hwnd)
            WinShow(w.hwnd)
    }
    if found.Length
        SetTimer ConsoleReclaim, -1500
}
