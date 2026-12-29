#if CHECKS
    import AppKit

    extension App {
        func checkShortcuts() {
            let saved = prefs
            let frames = windows.map(\.frame)
            let tab = player.configTab
            let focus = player.eqFocused
            let savedMessage = (message, messageUntil)
            defer {
                popup.close()
                prefs = saved
                player.configTab = tab
                player.eqFocused = focus
                playlist.selected = []
                playlist.offset = 0
                (message, messageUntil) = savedMessage
                for (window, frame) in zip(windows, frames) { window.setFrame(frame, display: true) }
                resizeMain(width: frames[0].width)
                configureWindows()
                list.makeKeyAndOrderFront(nil)
                refresh()
            }
            func event(
                _ window: NSWindow, _ text: String, _ flags: NSEvent.ModifierFlags = [], _ code: UInt16 = 0
            ) -> NSEvent {
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags,
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: text,
                    charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
            }
            func press(
                _ window: NSWindow, _ text: String, _ flags: NSEvent.ModifierFlags = [], _ code: UInt16 = 0
            ) {
                let e = event(window, text, flags, code)
                precondition(key(e), "Unbound key " + Shortcuts.chord(e))
            }
            func check(
                _ window: NSWindow, _ text: String, _ flags: NSEvent.ModifierFlags, _ code: UInt16,
                _ id: String
            ) {
                let chord = Shortcuts.chord(event(window, text, flags, code))
                precondition(
                    Shortcuts.command(chord, table: window.contentView as? LibraryView, equalizer: false)
                        == id, chord)
            }
            for (code, id) in [
                (65, "jump"), (82, "open"), (83, "minusTen"), (84, "volumeDown"), (85, "plusTen"),
                (86, "previous"), (87, "play"), (88, "next"), (89, "back"), (91, "volumeUp"), (92, "forward"),
                (114, "folder"), (122, "help"),
            ] {
                check(main, "", [], UInt16(code), id)
            }
            check(main, "", .control, 122, "about")
            check(main, "l", [], 37, "open")
            check(list, "l", [], 37, "addFiles")
            check(list, "l", .shift, 37, "addFolder")
            check(list, "l", .control, 37, "addURL")
            check(list, "", .control, 82, "addURL")
            check(list, "e", .control, 14, "editLocation")
            check(list, "o", .control, 31, "load")
            check(list, "s", .control, 1, "save")
            check(main, "n", [.option, .control], 45, "newInstance")
            check(main, "v", .option, 9, "video")
            check(main, "v", .shift, 9, "fade")
            player.configTab = 2
            prefs.showEQ = true
            player.shaded = false
            func checkThemeKey(_ code: UInt16, row: Int) {
                press(main, "", [], code)
                let index = SkinTheme.order[row]
                precondition(player.themes.selection == index && prefs.theme == index)
                precondition(SkinTheme.current === SkinTheme.all[index])
                precondition(library.search.textColor == NSColor.lcdInk)
            }
            let last = SkinTheme.order.count - 1
            checkThemeKey(119, row: last)  // End
            checkThemeKey(125, row: last)  // Down at the bottom
            checkThemeKey(126, row: last - 1)
            checkThemeKey(115, row: 0)  // Home
            checkThemeKey(126, row: 0)  // Up at the top
            checkThemeKey(125, row: 1)
            checkThemeKey(121, row: 5)  // Page Down
            checkThemeKey(116, row: 1)  // Page Up
            checkThemeKey(126, row: 0)
            press(main, "\r", [], 36)
            precondition(prefs.theme == 0 && prefs.volume == saved.volume)
            print("Immediate keyboard theme changes, page navigation and list boundaries passed")
            player.configTab = tab
            prefs.showEQ = saved.showEQ
            check(main, "v", .control, 9, "after")
            precondition(!key(event(main, "x", .option, 7)))
            main.makeKeyAndOrderFront(nil)
            for (i, page) in Shortcuts.helpPages.enumerated() {
                let dialog = PlayerDialog(
                    "Keys • " + page.0, text: page.1, primary: "Next", secondary: "Close")
                let timer = Timer(timeInterval: 0.08, repeats: false) { _ in
                    self.capture(dialog, "keys-\(i)")
                    self.click(dialog, dialog.w - 126, dialog.h - 24, "secondary")
                }
                RunLoop.main.add(timer, forMode: .modalPanel)
                precondition(!dialog.run() && !timer.isValid)
            }
            prefs.showEQ = false
            player.shaded = false
            resizeMain()
            // Exercise the actual local event monitor and keyboard menus as well as the dispatcher.
            NSApp.sendEvent(event(main, "t", .control, 17))
            precondition(prefs.remaining != saved.remaining)
            NSApp.sendEvent(event(main, "f", .option, 3))
            precondition(popup.lists.first?.items.first?.title == "File")
            NSApp.sendEvent(event(main, "", [], 53))
            precondition(!popup.isOpen)
            press(main, "i", .option)
            precondition(player.openHeading == "menu:View")
            popup.close()
            press(main, "w", .option)
            precondition(!main.isVisible)
            press(list, "w", .option)
            precondition(main.isVisible)
            press(main, "p", .control)
            precondition(player.configTab == 1 && prefs.showEQ)
            press(main, "s", .option)
            precondition(player.configTab == 2 && prefs.showEQ)
            press(main, "g", .option)
            precondition(player.configTab == 0 && player.eqFocused)
            prefs.gains = Array(repeating: 0, count: 11)
            for c in "1234567890" { press(main, String(c)) }
            press(main, "`")
            precondition(prefs.gains.allSatisfy { $0 == 1 })
            for c in "qwertyuiop" { press(main, String(c)) }
            press(main, "", [], 48)
            precondition(prefs.gains.allSatisfy { $0 == 0 })
            press(main, "n")
            press(main, "a")
            precondition(prefs.eq != saved.eq && prefs.autoEQ != saved.autoEQ)
            press(main, "s")
            precondition(popup.lists.first?.items.first?.title == "Save Preset…")
            popup.close()
            press(main, "s", [.control, .option])
            precondition(popup.lists.first?.items.first?.title == presets.keys.sorted().first)
            popup.close()
            press(main, "g", .option)
            press(main, "s")
            precondition(!prefs.showEQ && prefs.queue.shuffle != saved.queue.shuffle)
            press(main, "w", .control)
            precondition(player.shaded)
            resizeMain(width: 768 * prefs.scale)
            capture(player, "shade-keys")
            precondition(player.tickerLine.shaded)
            press(main, "w", .control)
            press(main, "k", [.control, .shift])
            precondition(video.isVisible)
            press(main, "k", [.control, .shift])
            precondition(!video.isVisible)
            press(main, "", .control, 48)
            precondition(lib.isKeyWindow || !NSApp.isActive)
            list.makeKeyAndOrderFront(nil)
            let full = list.frame
            press(list, "w", .control)
            precondition(
                abs(playlist.h - 30) < 0.01 && !player.shaded
                    && abs(list.frame.height - 30 * prefs.scale) <= 0.51,
                "Playlist shade \(playlist.h) frame \(list.frame), main shaded \(player.shaded)")
            capture(playlist, "playlist-shade")
            press(list, "w", .control)
            precondition(list.frame == full)
            let original = playlist.rows
            press(list, "", [], 119)
            precondition(playlist.selected.first == original.count - 1)
            press(list, "", [], 115)
            press(list, "", .shift, 125)
            press(list, "", .option, 125)
            precondition(
                playlist.selected == IndexSet([1, 2]) && current == original[0] && prefs.queue.index == 1)
            press(list, "", .option, 126)
            precondition(playlist.rows == original && playlist.selected == IndexSet([0, 1]))
            press(list, "i", .control)
            precondition(playlist.selected.count == original.count - 2)
            press(list, "a", .control)
            precondition(playlist.selected.count == original.count)
            press(list, "", [], 116)
            press(list, "", [], 121)
            precondition(playlist.selected.count == 1)
            press(list, "r", .control)
            precondition(playlist.rows == Array(original.reversed()))
            press(list, "!", [.control, .shift], 18)
            precondition(
                playlist.rows
                    == original.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
            press(list, "@", [.control, .shift], 19)
            press(list, "#", [.control, .shift], 20)
            precondition(
                playlist.rows
                    == original.sorted {
                        $0.location.localizedStandardCompare($1.location) == .orderedAscending
                    })
            prefs.queue.tracks.append(Track(URL(fileURLWithPath: "/missing-" + UUID().uuidString)))
            refresh()
            press(list, "", .option, 117)
            precondition(playlist.rows.count == original.count)
            playlist.selected = IndexSet([0, 2])
            press(list, "", .control, 117)
            precondition(playlist.rows.count == 2)
            press(list, "", [.control, .shift], 51)
            precondition(playlist.rows.isEmpty)
            print("Keyboard routing, menu, keypad, both windowshades, playlist and all EQ key checks passed")
        }
    }
#endif
