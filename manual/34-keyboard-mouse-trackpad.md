# Keyboard, Mouse, Trackpad

### Keyboard layouts

Letters follow your keyboard layout, as they do in Hyprland. Punctuation keys (`,` `-` `=` `` ` ``) are bound by their physical position instead, so they're in the same place on AZERTY and QWERTZ as on QWERTY.

Windows switches between layouts with `Win + Space`, and Winarchy uses that key for the Omarchy menu. The installer asks about it when you have more than one layout. Either way, `Alt + Shift` still switches layouts, and `"takeOverWinSpace": false` in your settings gives `Win + Space` back to Windows; the menu then stays on `Super + Alt + Space`, and the launcher on `Alt + Space`.

Add a layout under _Setup > Input_ in the Omarchy menu.

### Mouse

When you open or switch apps with the keyboard, the pointer hides in place. A small bump won't send your typing to another window. Move the mouse to resume pointing, or click once to reveal the pointer without selecting anything.

Focus follows the mouse. Point at a window to type in it. Moving onto another monitor focuses it even over a gap or the bar, so the next app opens there. While the OMP console (`Super + Escape`) is down, focus follows the pointer between its windows only. A click outside closes the console. Set `"focusFollowsCursor": false` to turn off hover focus.

`Super + drag` moves a window from anywhere inside it, and `Super + right drag` resizes it. `Super + scroll wheel` goes to the next or previous workspace.

### Trackpad

On a laptop, _Trigger > Hardware > Touchpad_ opens Windows' touchpad settings, for speed, gestures and turning it off while typing.
