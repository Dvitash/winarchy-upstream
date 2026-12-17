; Never activate an unused slot. Prefer this monitor, then a single match elsewhere.
FocusFullscreenSlot(slot, *) {
    list := WorkspaceList(GlazeQuery("workspaces"))
    target := "", matches := 0
    monitor := (here := CursorWorkspace(list)) ? here.monitor : ""
    for ws in list {
        if !RegExMatch(ws.name, "^fs\d+-" slot "$")
            continue
        target := ws.name
        matches++
        if ws.monitor = monitor {
            matches := 1
            break
        }
    }
    if matches = 1
        SelectWorkspace(target)
}

; Selecting an already displayed slot doesn't generate a workspace transition.
SelectWorkspace(name) {
    global GameHome
    if WorkspaceCommand("focus --workspace " name) && GameHome.Count
        GameWorkspaceSync(name)
}

WorkspaceCommand(cmd) {
    reply := GlazeSocket.Request("command " cmd, &sent)
    ; A lost acknowledgement doesn't mean a move or wheel step failed. Never send it twice.
    if sent
        return InStr(reply, '"success":true}') != 0
    return FullscreenCommand(cmd)
}

; The displayed workspace on the monitor under the mouse. GlazeWM keeps keyboard focus on
; the last monitor with a focused window, so pointing at an empty desktop elsewhere leaves
; the focused workspace behind; the number keys follow the pointer instead. Workspace
; rects stop short of the bar and gaps, so the nearest one wins.
CursorWorkspace(list) {
    PerMonitorDpi()
    DllCall("GetCursorPos", "int64*", &pt := 0)
    x := pt << 32 >> 32, y := pt >> 32
    best := 0, bestDist := 0
    for ws in list {
        if !ws.displayed
            continue
        dx := Max(ws.x - x, 0, x - (ws.x + ws.w)), dy := Max(ws.y - y, 0, y - (ws.y + ws.h))
        dist := dx * dx + dy * dy
        if !best || dist < bestDist
            best := ws, bestDist := dist
    }
    return best
}

; Number keys still address the five regular workspaces while a temporary one is active.
WorkspaceGroup(ws, list) {
    if IsInteger(ws.name)
        return (Integer(ws.name) - 1) // 5
    if RegExMatch(ws.name, "^fs(\d+)-", &m)
        return Integer(m[1])
    for peer in list
        if peer.monitor = ws.monitor && IsInteger(peer.name)
            return (Integer(peer.name) - 1) // 5
    return -1
}

; A GlazeWM command must finish before the next one (move, then focus).
FullscreenCommand(cmd) {
    global GlazeCli
    try return RunWait('"' GlazeCli '" command ' cmd, , "Hide") = 0
    return false
}

; The hotkey host reloads on updates. Window properties live only as long as the HWND.
RecoverFullscreenHomes() {
    global FullscreenHomes, GameHome, GameParked
    DetectHiddenWindows true
    for hwnd in WinGetList() {
        home := DllCall("GetPropW", "ptr", hwnd, "str", "winarchy.fs.home", "ptr")
        if !home
            continue
        number := DllCall("GetPropW", "ptr", hwnd, "str", "winarchy.fs.slot", "ptr")
        if !number
            continue
        slot := "fs" ((home - 1) // 5) "-" number
        json := GlazeQuery("workspaces")
        for ws in WorkspaceList(json) {
            if ws.name != slot
                continue
            info := GlazeWindowInfo(hwnd, json)
            if info && info.workspace != ws.id
                break
            FullscreenHomes[hwnd] := {home: String(home), slot: slot, managed: !!info, leaving: false}
            if !info {
                GameHome[hwnd] := slot
                if !ws.displayed
                    GameParked[hwnd] := A_TickCount
            }
        }
    }
    DetectHiddenWindows false
}

; Reuse the bar's coverage scan. Never poll the CLI on steady fullscreen frames.
SyncFullscreenHomes(covered) {
    global FullscreenHomes, FullscreenChanging, GameParked
    static candidate := 0, retryAfter := 0
    if FullscreenChanging || (!FullscreenHomes.Count && !covered.Count && !candidate)
        return
    FullscreenChanging := true
    try {
        for hwnd, entry in FullscreenHomes {
            live := DllCall("IsWindow", "ptr", hwnd)
            if live && (DllCall("IsIconic", "ptr", hwnd) || IsCloaked(hwnd) || CoversBar(hwnd)
                || (!entry.managed && KeepGameSlot(hwnd))) {
                entry.leaving := false
                continue
            }
            ; A mode switch can shrink a game for a frame.
            if live && !entry.leaving {
                entry.leaving := true
                continue
            }
            LeaveFullscreenSpace(hwnd, entry, live)
        }
        fg := WinExist("A")
        if !fg || !covered.Count || FullscreenHomes.Has(fg) || GameParked.Has(fg)
            || !CoversBar(fg) || WinActive("Omarchy Screensaver ahk_exe WindowsTerminal.exe") {
            candidate := 0
            return
        }
        ; Let the auto-tiler settle and IsGame finish handing native games back to Windows.
        if candidate != fg {
            candidate := fg, retryAfter := 0
            return
        }
        if A_TickCount >= retryAfter {
            retryAfter := A_TickCount + 3000
            EnterFullscreenSpace(fg)
        }
    } finally {
        FullscreenChanging := false
    }
}

; Exclusive games can shrink their borderless window on each display switch.
; Don't evict a game while it is in the background or still covers the screen
; from the monitor origin in its topmost, frameless mode.
KeepGameSlot(hwnd) {
    global Games
    if !Games.Has(hwnd)
        return false
    if !WinActive(hwnd)
        return true
    try {
        if !(WinGetExStyle(hwnd) & 0x8) || WinGetStyle(hwnd) & 0xC40000
            return false
        WinGetPos &x, &y, &w, &h, hwnd
        MonitorGet MonitorOfWindow(hwnd), &l, &t, &r, &b
        return x = l && y = t && w >= (r - l) * 0.95 && h >= (b - t) * 0.95
    }
    return false
}

EnterFullscreenSpace(hwnd) {
    global FullscreenHomes, Games, GameHome
    if !InStr(GlazeQuery("paused"), '"data":false')
        return
    json := GlazeQuery("workspaces")
    list := WorkspaceList(json)
    if !list.Length || WinExist("A") != hwnd || !CoversBar(hwnd)
        return
    info := GlazeWindowInfo(hwnd, json)
    if info && Games.Has(hwnd)
        return
    source := HomeWorkspace(hwnd, info, json)
    used := Map(), group := -1, home := source
    for ws in list {
        if ws.name = source && ws.displayed
            group := WorkspaceGroup(ws, list)
        if ws.displayed || !ws.empty
            used[ws.name] := true
    }
    if group < 0
        return
    for other, entry in FullscreenHomes {
        used[entry.slot] := true
        if source = entry.slot
            home := entry.home
    }
    if !IsInteger(home) && home != "scratch"
        home := String(group * 5 + 1)
    loop Integer(Env("fullscreenSlots", "0")) {
        slot := "fs" group "-" A_Index
        if used.Has(slot)
            continue
        if info && !FullscreenCommand("--id " info.id " move --workspace " slot)
            return
        if !FullscreenCommand("focus --workspace " slot) {
            if info
                FullscreenCommand("--id " info.id " move --workspace " source)
            return
        }
        ; Ignored windows have no GlazeWM child. Keep the empty workspace in the bar
        ; while the game is parked and let the existing game hooks restore it.
        if !info {
            GameHome[hwnd] := slot
            FullscreenCommand("update-workspace-config --workspace " slot " --keep-alive true")
            GameShow(hwnd, true)
        }
        FullscreenHomes[hwnd] := {home: home, slot: slot, managed: !!info, leaving: false}
        if IsInteger(home) {
            DllCall("SetPropW", "ptr", hwnd, "str", "winarchy.fs.home", "ptr", Integer(home))
            DllCall("SetPropW", "ptr", hwnd, "str", "winarchy.fs.slot", "ptr", A_Index)
        }
        WmLog("fullscreen: " hwnd " from " home " to " slot)
        return
    }
}

LeaveFullscreenSpace(hwnd, entry, live) {
    global FullscreenHomes, GameHome, GameParked, Games
    if !InStr(GlazeQuery("paused"), '"data":false')
        return
    json := GlazeQuery("workspaces")
    list := WorkspaceList(json)
    if !list.Length
        return
    for ws in list {
        if ws.name != entry.slot
            continue
        if entry.managed && live {
            ; Respect a window the user already moved out by hand.
            info := GlazeWindowInfo(hwnd, json)
            if !info || info.workspace != ws.id
                break
            if !FullscreenCommand("--id " info.id " move --workspace " entry.home)
                return
        }
        if !entry.managed
            FullscreenCommand("update-workspace-config --workspace " ws.name " --keep-alive false")
        if ws.focused && (ws.empty || (entry.managed && live)) {
            returnFocus := live && !entry.managed && WinActive(hwnd)
            FullscreenCommand("focus --workspace " entry.home)
            if returnFocus
                GameShow(hwnd, true)
        }
        break
    }
    if !entry.managed {
        if live && Games.Has(hwnd)
            GameHome[hwnd] := entry.home
        else if GameHome.Has(hwnd)
            GameHome.Delete(hwnd)
        if GameParked.Has(hwnd)
            GameParked.Delete(hwnd)
    }
    if live {
        DllCall("RemovePropW", "ptr", hwnd, "str", "winarchy.fs.home", "ptr")
        DllCall("RemovePropW", "ptr", hwnd, "str", "winarchy.fs.slot", "ptr")
    }
    FullscreenHomes.Delete(hwnd)
    WmLog("fullscreen: released " entry.slot " for " hwnd)
}
