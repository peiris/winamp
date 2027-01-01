import AVFoundation
import AppKit

extension App {
    #if CHECKS
        func capture(_ view: NSView, _ name: String) {
            view.displayIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            if view is Surface {
                for x in [0, rep.pixelsWide - 1] {
                    for y in [0, rep.pixelsHigh - 1] {
                        precondition(rep.colorAt(x: x, y: y)!.alphaComponent == 0, "Opaque corner in " + name)
                    }
                }
            }
            if let surface = view as? Surface, CommandLine.arguments.contains("--previews"),
                [
                    "reference-list", "reference-player", "ticker", "eq", "player", "playing", "wide",
                    "visualization", "playlist", "icons-150",
                    "icons-active", "eq-active", "library", "options", "themes", "shade", "shade-wide",
                    "music-search", "suggestions", "video-frame", "grapes",
                ]
                .contains(name) || name.hasPrefix("theme-")
            {
                // Use the logical canvas, independent of the NSWindow zoom and screen backing scale.
                var page = surface.bounds
                let url = URL(fileURLWithPath: ".build/\(name).pdf")
                let pdf = CGContext(url as CFURL, mediaBox: &page, nil)!
                pdf.beginPDFPage(nil)
                pdf.translateBy(x: 0, y: page.height)
                pdf.scaleBy(x: 1, y: -1)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: true)
                // Quartz flattens a mesh when drawing into a second PDF. Save the original
                // projected vertices and transform for scripts/previews.py to reinsert.
                var parts = [[String: Any]]()
                Hardware.exportMesh = { data, matrix in
                    parts.append([
                        "mesh": data.base64EncodedString(),
                        "matrix": [matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty],
                    ])
                }
                surface.draw(page)
                if let library = surface as? LibraryView, !library.isQueue {
                    library.search.cell?.draw(withFrame: library.search.frame, in: library)
                }
                Hardware.exportMesh = nil
                try! JSONSerialization.data(withJSONObject: parts).write(
                    to: url.deletingPathExtension().appendingPathExtension("json"))
                NSGraphicsContext.restoreGraphicsState()
                pdf.endPDFPage()
                pdf.closePDF()
            }
            if view === player {
                func alpha(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
                    let px = Int((x + 0.5) * CGFloat(rep.pixelsWide) / player.w)
                    let py = Int((y + 0.5) * CGFloat(rep.pixelsHigh) / player.h)
                    return rep.colorAt(x: px, y: py)!.alphaComponent
                }
                if player.shaded {
                    precondition(alpha(0, 0) == 0 && alpha(player.w - 1, 24) == 0)
                } else {
                    precondition(alpha(0, 193) == 0 && alpha(player.w - 1, 193) == 0)
                    if prefs.showEQ {
                        for y in [200.0, 240, 290, 320] {
                            precondition(
                                alpha(3, y) == 0 && alpha(player.w - 4, y) == 0,
                                "Opaque drawer margins in " + name)
                            precondition(
                                alpha(11, y) == 1 && alpha(player.w - 13, y) == 1,
                                "Missing drawer bevel in " + name)
                        }
                        precondition(alpha(10, 333) == 0 && alpha(player.w - 11, 333) == 0)
                    }
                }
            }
            if view === library && name.hasPrefix("search-narrow") {
                let sx = CGFloat(rep.pixelsWide) / library.w
                let sy = CGFloat(rep.pixelsHigh) / library.h
                // The divider samples the same metal as both edges of the case.
                func brightness(_ y: CGFloat) -> CGFloat {
                    rep.colorAt(x: Int((library.sidebar + 5) * sx), y: Int(y * sy))!
                        .usingColorSpace(.sRGB)!.brightnessComponent
                }
                precondition(brightness(60) - brightness(library.h - 55) > 0.09)
                precondition(abs(brightness(library.h - 35) - brightness(library.h - 33)) < 0.08)
            }
            let data = rep.representation(using: .png, properties: [:])!
            try! data.write(to: URL(fileURLWithPath: ".build/\(name).png"))
        }
        // Route mouse events straight to app views without moving the system cursor.
        func click(
            _ view: Surface, _ x: CGFloat, _ y: CGFloat, _ expected: String, count: Int = 1,
            flags: NSEvent.ModifierFlags = []
        ) {
            view.displayIfNeeded()
            let point = P(x: x, y: y)
            precondition(
                view.target(point) == expected,
                "Expected " + expected + " got " + view.target(point) + " hits "
                    + String(describing: view.hits))
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: type, location: view.convert(point, to: nil), modifierFlags: flags,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: view.window!.windowNumber,
                    context: nil, eventNumber: 1, clickCount: count, pressure: 1)!
                if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
            }
        }
        private func mouse(_ view: NSView, _ point: P, _ type: NSEvent.EventType) {
            let event = NSEvent.mouseEvent(
                with: type, location: view.convert(point, to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: view.window!.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            NSApp.sendEvent(event)
        }
        // Send the click through NSWindow so the editor really resigns focus.
        private func clickSuggestion(_ index: Int, cancel: Bool = false) {
            library.displayIfNeeded()
            let query = library.suggestions.items[index]
            let original = library.search.stringValue
            let row = library.hits.first { $0.0 == "suggestion:\(index)" }!.1
            let point = P(x: row.midX, y: row.midY)
            mouse(library, point, .mouseMoved)
            mouse(library, point, .leftMouseDown)
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))
            library.displayIfNeeded()
            precondition(library.suggestions.items.indices.contains(index))
            precondition(library.search.stringValue == original)
            if cancel {
                let outside = P(x: row.minX - 12, y: point.y)
                mouse(library, outside, .leftMouseDragged)
                mouse(library, outside, .leftMouseUp)
                precondition(library.search.stringValue == original && !library.showingResults)
            } else {
                mouse(library, point, .leftMouseUp)
                precondition(library.search.stringValue == query)
                precondition(library.showingResults && library.rows.isEmpty)
            }
            precondition(library.suggestions.items.isEmpty)
        }
        func checkMenus() {
            func key(_ code: UInt16) {
                let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: main.windowNumber,
                    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                    keyCode: code)!
                NSApp.sendEvent(event)
            }
            mouse(player, P(x: 18, y: 30), .leftMouseDown)
            mouse(player, P(x: 18, y: 30), .leftMouseUp)
            precondition(popup.lists.count == 1 && player.openHeading == "menu:File")
            let file = popup.lists[0]
            let bookmark = file.items.firstIndex(where: { $0.title == "Play Bookmark" })!
            mouse(file, P(x: 36, y: file.rows[bookmark].midY), .mouseMoved)
            precondition(file.selected == bookmark)
            key(124)
            precondition(popup.lists.count == 2)
            let child = popup.lists[1]
            precondition(child.items.last?.title == prefs.bookmarks.last?.title)
            if prefs.scale == Settings.defaultScale {
                capture(file, "file-menu")
                capture(child, "bookmarks-menu")
            }
            key(53)
            precondition(popup.lists.count == 1)
            mouse(player, P(x: 54, y: 30), .mouseMoved)
            precondition(player.openHeading == "menu:Play")
            let playMenu = popup.lists[0]
            let shuffle = playMenu.items.firstIndex(where: { $0.title == "Shuffle" })!
            let p = P(x: 33.5, y: playMenu.rows[shuffle].midY)
            let old = prefs.queue.shuffle
            mouse(playMenu, p, .leftMouseDown)
            mouse(playMenu, p, .leftMouseUp)
            precondition(!popup.isOpen && prefs.queue.shuffle != old)
            action("shuffle")
            player.showHeading("menu:Options")
            key(125)
            key(53)
            precondition(!popup.isOpen)
            print("Menu mouse and keyboard checks passed", prefs.scale)
        }
        func checkPlayerIcons() {
            let saved = prefs
            defer {
                prefs = saved
                duration = 0
                elapsed = 0
                status = .stopped
                spectrum = Spectrum()
                resizeMain(width: 425 * prefs.scale)
            }
            elapsed = 46
            duration = 169
            status = .playing
            prefs.volume = 98
            prefs.eq = true
            previewSpectrum()
            for (index, scale) in Settings.scales.enumerated() {
                prefs.scale = scale
                resizeMain(width: 425 * scale)
                capture(player, "icons-\(Settings.scalePercentages[index])")
                for (id, left, right) in [("open", 322.0, 344.0), ("pl", 353, 379), ("ml", 384, 410)] {
                    for x in [left, right - 0.5] {
                        precondition(player.target(P(x: x, y: 139)) == id)
                    }
                }
                for (x, y, id) in [
                    (389.0, 77.0, "repeat"), (389, 104, "shuffle"), (221, 84, "repeat"), (239, 84, "shuffle"),
                    (206, 175, "mute"), (333, 139, "open"), (366, 139, "pl"), (397, 139, "ml"),
                    (397, 174, "about"), (13.5, 11, "system"), (382, 11, "minimize"), (396, 11, "shade"),
                    (411, 11, "quit"),
                ] {
                    precondition(player.target(P(x: x, y: y)) == id, id)
                }
            }
            prefs.queue.loop = 2
            prefs.queue.shuffle = true
            prefs.muted = true
            status = .paused
            capture(player, "icons-active")
            print("Player icon checks passed")
            let sample = "Eminem - When I'm Gone (Official Music Video)"
            prefs.queue.tracks = [Track(URL(fileURLWithPath: "/sample"), title: sample)]
            prefs.queue.index = 0
            messageUntil = .distantPast
            status = .playing
            prefs.scale = Settings.scales[2]
            resizeMain(width: 614 * prefs.scale)
            capture(player, "ticker")
            precondition(player.tickerLine.width == CGFloat(sample.count) * 11.5 && !player.tickerOverflows)
            resizeMain(width: 425 * prefs.scale)
            capture(player, "ticker-start")
            precondition(player.tickerOverflows)
            player.titleStart = Date(timeIntervalSinceNow: -4)
            capture(player, "ticker-scroll")
            precondition(TickerLine("WINAMP", shaded: true).width == 42)
            precondition(TickerLine("歌 WINAMP", shaded: false).width > 80)
            print("Song ticker checks passed")
        }
        private func checkShadeLayout(_ scale: CGFloat) {
            player.shaded = true
            defer {
                player.shaded = false
                resizeMain(width: 425 * scale)
            }
            for width in [425.0, 495, 496, 519, 520, 613, 687, 688, 864] {
                resizeMain(width: width * scale)
                player.display()
                precondition(
                    abs(player.h - 30) < 0.01 && abs(player.w - width) < 0.01,
                    "Shade at \(scale), \(width) got \(player.size)")
                for (x, y, key) in [
                    (43.0, 15, "previous"), (69, 15, "play"), (95, 15, "pause"), (122, 15, "stop"),
                    (147, 15, "next"), (185, 17, "mute"), (231, 20, "volume"),
                    (283, 17, "open"), (307, 17, "pl"), (329, 17, "ml"),
                    (width - 60, 15.5, "resize"), (width - 29, 11, "shade"), (width - 14.5, 11, "quit"),
                ] {
                    precondition(player.target(P(x: x, y: y)) == key, "Windowshade " + key)
                }
                for (id, threshold) in [("time", 495.0), ("seek", 495), ("info", 519), ("visual", 687)] {
                    precondition(player.hits.contains { $0.0 == id } == (width > threshold), id)
                }
                if width == 613 && scale == Settings.scales[2] { capture(player, "shade-wide") }
            }
        }
        func checkReference() {
            let saved = prefs
            let original = main.frame
            let originalList = list.frame
            let originalMessage = (message, messageUntil)
            let wasVisible = lib.isVisible
            let oldStatus = status
            let oldTime = (elapsed, duration)
            defer {
                prefs = saved
                status = oldStatus
                (elapsed, duration) = oldTime
                (message, messageUntil) = originalMessage
                spectrum = Spectrum()
                resizeMain(width: original.width)
                main.setFrame(original, display: false)
                list.setFrame(originalList, display: false)
                list.applyZoom()
                if wasVisible { lib.orderFront(nil) }
                playlist.offset = 0
                playlist.selected = []
                refresh()
            }
            // Track metadata from the supplied screenshot. No media is loaded.
            let titles = [
                "The Sun Always Shines on Tv", "Shine on", "Time", "Goodbye Says it All",
                "I Don't Care (Feat Silvy)", "Wish", "Closer", "Breathe Without You", "November",
                "Wide Awake", "Hiding to You", "Sleepwalker", "Walk Away", "Maybe (Feat Regi)",
            ]
            let times: [Double] = [275, 181, 192, 191, 273, 248, 231, 257, 171, 190, 202, 210, 304, 250]
            prefs.queue.tracks = titles.enumerated().map { i, name in
                var t = Track(URL(fileURLWithPath: "/sample-\(i)"), title: "Milk Inc - " + name)
                t.duration = times[i]
                return t
            }
            prefs.queue.select(8)
            prefs.queue.loop = 0
            prefs.queue.shuffle = false
            prefs.showEQ = false
            prefs.eq = false
            prefs.remaining = false
            prefs.muted = false
            prefs.volume = 74
            status = .playing
            duration = 171
            elapsed = 63
            messageUntil = .distantPast
            previewSpectrum()
            lib.orderOut(nil)
            main.makeKeyAndOrderFront(nil)
            resizeMain(width: 425 * prefs.scale)
            list.resize(NSSize(width: 425, height: 318))
            list.setFrameTopLeftPoint(P(x: main.frame.minX, y: main.frame.minY))
            refresh()
            playlist.reveal(8)
            for (index, zoom) in Settings.scales.enumerated() {
                prefs.scale = zoom
                resizeMain(width: 425 * zoom)
                for win in windows {
                    let view = win.contentView!
                    precondition(
                        win.zoomFactor == zoom && abs(view.bounds.width - win.logicalSize.width) < 0.01
                            && abs(view.bounds.height - win.logicalSize.height) < 0.01,
                        "Scale error in \(win.title) \(zoom) \(view.bounds) \(win.logicalSize)")
                }
                precondition(
                    abs(main.frame.width - list.frame.width) < 1 && abs(main.frame.minY - list.frame.maxY) < 1
                )
                precondition(playlist.visibleCount == 14)
                let suffix = index == 2 ? "" : "-" + String(Settings.scalePercentages[index])
                capture(player, "reference-player" + suffix)
                capture(playlist, "reference-list" + suffix)
                checkShadeLayout(zoom)
                if index == 2 {
                    let section = library.section
                    let lastQuery = library.search.stringValue
                    library.choose("YouTube", focusSearch: false)
                    let size = lib.logicalSize
                    library.resizeWindow(624, 444)
                    library.search.stringValue = "Milk Inc"
                    library.showResults(prefs.queue.tracks)
                    library.reveal(8)
                    capture(library, "music-search")
                    lib.resize(size)
                    library.search.stringValue = lastQuery
                    library.choose(section)
                }
                precondition(playlist.target(P(x: 125, y: 184)) == "row8")
                precondition(playlist.target(P(x: 12, y: 216)) == "row10")
                precondition(playlist.target(P(x: 399.5, y: 11)) == "shade")
                precondition(playlist.target(P(x: 313, y: 302.5)) == "Manage")
                precondition(playlist.target(P(x: 17, y: 31)) == "menu:File")
                precondition(library.search.frame.maxX <= library.w)
                click(playlist, 30, 301, "Add")
                precondition(popup.isOpen)
                let panel = popup.lists[0]
                precondition(abs(panel.frame.width / panel.bounds.width - zoom) < 0.02)
                capture(panel, "playlist-add" + suffix)
                popup.close()
            }
            print("Stacked player, playlist and shared window scales passed")
        }
        func checkWideLayout() {
            let previous = prefs
            defer {
                prefs = previous
                elapsed = 0
                status = .stopped
                spectrum = Spectrum()
                resizeMain(width: 425)
                refresh()
            }
            prefs.queue.tracks = [Track(URL(string: "https://example.org/radio")!, title: "NRJ HITS")]
            prefs.queue.index = 0
            prefs.volume = 73
            prefs.gains = [0, -1, 0, 0, 0, -12, 9, 4, -7, 0, 0]
            status = .playing
            elapsed = 75
            messageUntil = .distantPast
            previewSpectrum()
            capture(player, "eq")
            player.pressed = "play"
            player.needsDisplay = true
            capture(player, "pressed")
            player.pressed = ""
            player.needsDisplay = true
            scope.needsDisplay = true
            capture(scope, "visualization")
            let oldSize = video.logicalSize
            scope.resizeWindow(827, 443)
            capture(scope, "visualization-resized")
            video.contentView = VideoView(frame: R(origin: .zero, size: oldSize))
            video.applyZoom()
            checkVideoControls(video.contentView as! VideoView)
            let originalDuration = duration
            duration = 210
            video.contentView?.needsDisplay = true
            capture(video.contentView!, "video-frame")
            duration = originalDuration
            video.contentView = scope
            video.resize(oldSize)
            for width in [425.0, 426, 496, 589, 732, 974] {
                resizeMain(width: width * prefs.scale)
                player.display()
                precondition(player.target(P(x: width - 12, y: 179)) == "resize")
                precondition(player.target(P(x: width - 69.5, y: 324)) == "config")
                precondition(player.target(P(x: player.eqLeft + 362.5, y: 245)) == "band10")
                precondition(player.target(P(x: player.eqLeft + 48, y: 318)) == "tab0")
                if width == 589 { capture(player, "wide") }
            }
            for (index, scale) in Settings.scales.enumerated() {
                prefs.scale = scale
                resizeMain(width: 589 * scale)
                messageUntil = .distantPast
                capture(player, "width-589-scale-\(Settings.scalePercentages[index])")
                checkMenus()
                click(player, player.balanceCenter, 213.5, "balance")
                precondition(prefs.balance == 0)
                for i in 0...10 {
                    let x = player.eqLeft + (i == 0 ? 106 : 168.5 + 21.5 * CGFloat(i - 1))
                    click(player, x, 245, "band\(i)")
                    precondition(prefs.gains[i] == 0)
                }
            }
        }
        private func checkSearchField(_ suffix: String) {
            let field = library.search
            let saved = field.stringValue
            defer {
                lib.makeFirstResponder(library)
                field.stringValue = saved
            }
            var initialPrompt: [Bool]?
            func snapshot(_ mode: String) {
                library.display()
                let region = library.searchBar.bounds.insetBy(dx: -2, dy: -2)
                let rep = library.bitmapImageRepForCachingDisplay(in: region)!
                library.cacheDisplay(in: region, to: rep)
                if ["empty", "focus", "clear"].contains(mode) {
                    // Compare the lit pixels of the prompt, excluding the insertion caret.
                    let scale = CGFloat(rep.pixelsWide) / region.width
                    let start = Int((field.frame.minX - region.minX + 5) * scale)
                    var pixels = [Bool]()
                    for y in Int(5 * scale)..<Int(17 * scale) {
                        for x in start..<(start + Int(78 * scale)) {
                            pixels.append(rep.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!.redComponent > 0.5)
                        }
                    }
                    precondition(pixels.contains(true), "Missing search placeholder")
                    if let initialPrompt {
                        precondition(initialPrompt == pixels, "Search placeholder moved on " + mode + suffix)
                    } else {
                        initialPrompt = pixels
                    }
                }
                let data = rep.representation(using: .png, properties: [:])!
                try! data.write(to: URL(fileURLWithPath: ".build/field-\(mode)\(suffix).png"))
            }
            lib.makeKeyAndOrderFront(nil)
            lib.makeFirstResponder(library)
            field.stringValue = ""
            snapshot("empty")
            precondition(lib.makeFirstResponder(field))
            guard let editor = field.currentEditor() as? NSTextView else { fatalError("No search editor") }
            precondition(library.searchBar.editor == field.frame)
            precondition(field.frame.minX == library.searchBar.submit.maxX)
            precondition(abs(field.frame.maxX - library.searchBar.clear.minX) <= 0.5)
            let editorFrame = editor.convert(editor.bounds, to: library)
            precondition(
                library.searchBar.field.contains(editorFrame),
                "Field editor \(editorFrame) outside \(library.searchBar.field)")
            snapshot("focus")
            editor.insertText(
                "Search YouTube", replacementRange: NSRange(location: 0, length: 0))
            precondition(field.stringValue == "Search YouTube")
            snapshot("text")
            editor.selectAll(nil)
            snapshot("selected")
            lib.makeFirstResponder(library)
            snapshot("blur")
            precondition(lib.makeFirstResponder(field))
            editor.moveToEndOfLine(nil)
            editor.insertText(String(repeating: " long", count: 30), replacementRange: editor.selectedRange())
            precondition(field.stringValue.hasSuffix(" long"))
            snapshot("long")
            editor.selectAll(nil)
            editor.deleteBackward(nil)
            precondition(field.stringValue.isEmpty)
            snapshot("clear")
        }
        func checkPanels() {
            let originalScale = prefs.scale
            defer {
                prefs.scale = originalScale
                resizeMain(width: 425 * originalScale)
            }
            for (index, zoom) in Settings.scales.enumerated() {
                prefs.scale = zoom
                resizeMain(width: 425 * zoom)
                let suffix = "-" + String(Settings.scalePercentages[index])
                library.treeOffset = 0
                capture(library, "library" + suffix)
                let navigation = library.hits.map(\.0).filter { $0.hasPrefix("nav:") }
                precondition(
                    navigation.prefix(8) == [
                        "nav:Online Media", "nav:YouTube", "nav:Apple Music", "nav:NetEase Cloud Music", "nav:Radio Browser",
                        "nav:SHOUTcast", "nav:Internet TV", "nav:Local Library",
                    ])
                checkSearchField(suffix)
                capture(scope, "scope" + suffix)
                let old = video.logicalSize
                let frame = VideoView(frame: R(origin: .zero, size: old))
                video.contentView = frame
                video.applyZoom()
                capture(frame, "video-before" + suffix)
                checkVideoControls(frame)
                capture(frame, "video" + suffix)
                video.contentView = scope
                video.resize(old)
                let dialog = PlayerDialog(
                    "Edit Bookmark", inputs: [("Title", "Station"), ("URL", "https://example.org/radio")],
                    primary: "Save", secondary: "Cancel")
                let timer = Timer(timeInterval: 0.1, repeats: false) { _ in
                    self.capture(dialog, "edit" + suffix)
                    precondition((dialog.window as? AmpWindow)?.zoomFactor == CGFloat(zoom))
                    precondition(dialog.fields.allSatisfy { dialog.bounds.contains($0.frame) })
                    precondition(dialog.window?.firstResponder is NSTextView)
                    self.click(dialog, 360, dialog.h - 24, "secondary")
                }
                RunLoop.main.add(timer, forMode: .modalPanel)
                precondition(!dialog.run())
                precondition(!timer.isValid, "Modal must remain open until cancelled")
                let oldSection = library.section
                let queue = prefs.queue
                library.choose("YouTube")
                lib.makeFirstResponder(library)
                let tracks = (1...8).map {
                    Track(
                        URL(string: "https://music.youtube.com/watch?v=EXAMPLE000" + String($0))!,
                        title: "Artist - Track " + String($0))
                }
                library.showResults(tracks)
                capture(library, "search-results" + suffix)
                let priorSize = lib.logicalSize
                library.resizeWindow(624, 444)
                capture(library, "search-narrow" + suffix)
                checkSearchField("-youtube" + suffix)
                let actions = ["libraryMenu", "playSelection", "enqueue", "bookmark", "remove", "filter"]
                for action in actions {
                    guard let rect = library.hits.first(where: { $0.0 == action })?.1 else {
                        fatalError("Missing library key " + action)
                    }
                    precondition(library.bounds.contains(rect))
                    precondition(library.target(P(x: rect.midX, y: rect.midY)) == action)
                }
                precondition(library.target(P(x: 152.5, y: 31)) == "")
                precondition(library.target(P(x: 209, y: 31)) == "music:Songs")
                precondition(library.target(P(x: 270, y: 31)) == "music:Videos")
                precondition(library.searchBar.field.contains(library.search.frame))
                let bar = library.searchBar
                precondition(bar.text.minX - bar.submit.minX == 8.5 + 12 + 8.5)
                precondition(abs(bar.clear.maxX - bar.text.maxX - 25.5) <= 0.5)
                precondition(library.target(P(x: bar.submit.midX, y: 32.5)) == "searchSubmit")
                precondition(library.target(P(x: bar.clear.midX, y: 32.5)) == "")
                click(library, bar.submit.midX, 32.5, "searchSubmit")
                guard let editor = library.search.currentEditor() as? NSTextView else {
                    fatalError("Empty search should focus the editor")
                }
                editor.insertText("eminem", replacementRange: editor.selectedRange())
                capture(library, "search-editing" + suffix)
                precondition(library.search.stringValue == "eminem")
                let suggestions = library.suggestions
                let options = ["eminem", "eminem live", "eminem interviews", "eminem videos"]
                suggestions.present(options + ["EMINEM", ""], in: library)
                precondition(suggestions.items == options)
                editor.doCommand(by: #selector(NSResponder.moveDown(_:)))
                editor.doCommand(by: #selector(NSResponder.moveDown(_:)))
                precondition(suggestions.selected == 1 && editor.string == "eminem")
                capture(library, index == 0 ? "suggestions" : "suggestions" + suffix)
                editor.doCommand(by: #selector(NSResponder.moveUp(_:)))
                precondition(suggestions.selected == 0)
                editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
                precondition(suggestions.items.isEmpty && editor.string == "eminem")
                suggestions.present(options, in: library)
                editor.doCommand(by: #selector(NSResponder.moveUp(_:)))
                editor.doCommand(by: #selector(NSResponder.insertTab(_:)))
                precondition(suggestions.items.isEmpty && library.search.stringValue == options.last)
                precondition(library.showingResults && library.rows.isEmpty)
                click(library, bar.clear.midX, 32.5, "searchClear")
                guard let field = library.search.currentEditor() as? NSTextView else { fatalError() }
                field.insertText("emi", replacementRange: field.selectedRange())
                suggestions.present(options, in: library)
                clickSuggestion(2, cancel: true)
                precondition(lib.makeFirstResponder(library.search))
                suggestions.present(options, in: library)
                clickSuggestion(1)
                click(library, bar.clear.midX, 32.5, "searchClear")
                precondition(library.search.stringValue.isEmpty && library.search.currentEditor() != nil)
                precondition(suggestions.items.isEmpty)
                click(library, 270, 31, "music:Videos")
                capture(library, "video-mode" + suffix)
                click(library, 209, 31, "music:Songs")
                lib.makeFirstResponder(library)
                library.showResults(tracks)
                lib.resize(priorSize)
                precondition(library.rows == tracks && library.selected.first == 0)
                library.activateMusic(enqueue: true)
                precondition(prefs.queue.tracks.last == tracks.first)
                library.perform("remove")
                precondition(library.rows == Array(tracks.dropFirst()))
                library.choose(oldSection)
                prefs.queue = queue
                refresh()
                print("Library, video, visualization, edit, and search scaling passed", zoom)
            }
        }
        func runChecks() {
            setbuf(stdout, nil)
            precondition(showsMilkdrop == MilkdropView.isAvailable, "The visualization window starts without Milkdrop")
            prefs.milkdrop = false
            if CommandLine.arguments.contains("--skins") {
                checkDrawnSkins()
                exit(0)
            }
            precondition(Bundle.main.url(forResource: "Player", withExtension: "html") == nil)
            precondition(NSApp.dockTile.contentView == nil, "macOS must control the Dock icon")
            precondition(Bundle.main.object(forInfoDictionaryKey: "CFBundleIconName") as? String == "AppIcon")
            precondition(Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil)
            let metadata = try! Data(contentsOf: URL(fileURLWithPath: ".build/icon-renditions.json"))
            let entries = try! JSONSerialization.jsonObject(with: metadata) as! [[String: Any]]
            let stacks = entries.filter {
                $0["AssetType"] as? String == "IconImageStack" && $0["Name"] as? String == "AppIcon"
            }
            let backgrounds = ["NSAppearanceNameAqua", "NSAppearanceNameDarkAqua"].map { appearance in
                let stack = stacks.first { $0["Appearance"] as? String == appearance }
                let layers = stack?["Layers"] as? [[String: Any]]
                precondition((layers?.count ?? 0) >= 2, "Missing icon layers for " + appearance)
                return layers?.first?["SHA1Digest"] as? String
            }
            precondition(backgrounds[0] != nil && backgrounds[0] == backgrounds[1])
            precondition(
                Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: "Skin")?.isEmpty != false)
            print("Icon checks passed")
            precondition(prefs.scale == Settings.defaultScale && main.logicalSize == NSSize(width: Self.startWidth, height: 197))
            precondition(lib.logicalSize.width == main.logicalSize.width)
            resizeMain(width: 425)
            list.resize(NSSize(width: 425, height: 318))
            lib.resize(NSSize(width: 957.5, height: 419))
            capture(player, "player")
            checkPlayerIcons()
            capture(library, "library")
            precondition(library.section == "YouTube")
            precondition(library.search.accessibilityPlaceholderValue() == "Search YouTube")
            precondition(library.hits.contains { $0.0 == "nav:YouTube" })
            precondition(library.hits.contains { $0.0 == "music:Songs" })
            precondition(library.hits.contains { $0.0 == "music:Videos" })
            print("Media Library opens on YouTube")
            print("Bookmarks", prefs.bookmarks.count)
            let controls = player.accessibilityChildren()?.compactMap { $0 as? SkinControl } ?? []
            precondition(controls.contains(where: { $0.id == "play" && $0.accessibilityLabel() == "Play" }))
            precondition(controls.first(where: { $0.id == "volume" })!.accessibilityPerformIncrement())
            precondition(prefs.volume == 60)
            precondition(prefs.bookmarks.count > 10)
            for id in [
                "play", "pause", "next", "stop", "previous", "seek", "volume", "config", "repeat", "shuffle",
                "open", "pl", "ml", "mute", "video", "minimize", "shade", "quit", "resize", "about",
            ] {
                precondition(player.hits.contains { $0.0 == id }, id)
            }
            click(player, 391, 75.5, "repeat")
            precondition(prefs.queue.loop == 1)
            action("repeat")
            action("repeat")
            click(player, 391, 103, "shuffle")
            precondition(prefs.queue.shuffle)
            action("shuffle")
            click(player, 270, 181, "volume")
            precondition((46...50).contains(prefs.volume))
            click(player, 66, 73, "time")
            precondition(prefs.remaining)
            action("time")
            click(player, 399.5, 139, "ml")
            precondition(!lib.isVisible)
            click(player, 399.5, 139, "ml")
            precondition(lib.isVisible)
            precondition(library.section == "YouTube")
            action("bookmarks")
            precondition(library.rows == prefs.bookmarks)
            click(library, 246, 79, "row0")
            click(library, 272.5, 391, "enqueue")
            precondition(prefs.queue.tracks.count == 1)
            action("clear")
            click(player, 354, 185, "config")
            precondition(main.frame.size == NSSize(width: 425, height: 336))
            capture(player, "drawer")
            click(player, 192, 216, "band1")
            precondition(prefs.gains[1] > 0)
            click(player, 192, 235, "band1", count: 2)
            precondition(prefs.gains[1] == 0)
            click(player, 151, 317, "tab1")
            capture(player, "options")
            click(player, 247, 317, "tab2")
            capture(player, "themes")
            click(player, 42, 317, "tab0")
            checkSpectrum()
            checkSubwindows()
            checkDialogs()
            checkWideLayout()
            checkPanels()
            action("shade")
            capture(player, "shade")
            action("shade")
            action("scale3")
            capture(player, "large")
            action("scale0")
            precondition(main.frame.width == 425)
            action("scale2")
            precondition(main.frame.width == 638)
            action("shuffle")
            precondition(prefs.queue.shuffle)
            action("shuffle")
            for i in [1, 2, 0] {
                action("repeat")
                precondition(prefs.queue.loop == i)
            }
            action("mute")
            precondition(prefs.muted)
            click(player, 366, 139, "pl")
            add(Array(prefs.bookmarks.prefix(12)), replace: false)
            checkReference()
            capture(playlist, "playlist")
            checkPlaylistControls()
            checkShortcuts()
            click(playlist, 90, 77, "row1")
            precondition(playlist.selected.first == 1)
            let original = playlist.rows[1]
            reorder(1, 3)
            precondition(playlist.rows[3] == original)
            removeQueue(IndexSet(integer: 3))
            precondition(playlist.rows.count == 11)
            action("clear")
            precondition(prefs.queue.current == nil)
            action("pl")
            let url = URL(fileURLWithPath: ".build/check.wav")
            do {
                let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
                var settings = format.settings
                settings[AVLinearPCMIsNonInterleaved] = false
                let file = try AVAudioFile(forWriting: url, settings: settings)
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100 * 4)!
                buffer.frameLength = buffer.frameCapacity
                for channel in 0..<2 {
                    for i in 0..<Int(buffer.frameLength) {
                        buffer.floatChannelData![channel][i] = 0.05 * sin(Float(i) * 0.06)
                    }
                }
                try file.write(from: buffer)
            } catch { fatalError(error.localizedDescription) }
            checkResultTransport(url)
            add(
                [Track(url, title: "Test Track 123 - Audio"), Track(url, title: "Second Track")],
                replace: true)
            action("eq")
            action("preset:Rock")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                print("Local", self.status, self.elapsed, self.duration)
                precondition(self.elapsed > 0 && self.duration == 4)
                precondition(self.spectrum.measured && self.spectrum.levels.max()! > 0.25)
                print("Local spectrum", self.spectrum.levels.max()!)
                self.capture(self.player, "playing")
                self.click(self.player, 96, 169, "pause")
                precondition(self.status == .paused)
                self.checkEqualizer(self.deck!)
                self.click(self.player, 159.5, 139, "seek")
                precondition(abs(self.elapsed - 2) < 0.1)
                self.click(self.player, 61, 169, "play")
                precondition(self.status == .playing)
                self.click(self.player, 168, 169, "next")
                precondition(self.prefs.queue.index == 1)
                self.click(self.player, 23, 169, "previous")
                precondition(self.prefs.queue.index == 0)
                self.click(self.player, 132, 169, "stop")
                precondition(self.status == .stopped)
                self.action("config")
                print("Native control checks passed")
                self.prefs.crossfade = true
                self.prefs.fadeSeconds = 2
                self.playAt(0)
                self.seek(2.3)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    precondition(self.prefs.queue.index == 1 && self.outgoing != nil)
                    self.stop()
                    print("Local crossfade passed")
                    self.prefs.crossfade = false
                    self.playAt(0)
                    self.seek(1)
                    let engine = self.deck!.engine
                    engine.stop()
                    NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        precondition(engine.isRunning && self.status == .playing && self.elapsed > 1.2)
                        self.stop()
                        print("Output device change passed")
                        if CommandLine.arguments.contains("--online") {
                            self.verifyNativeSearch()
                        } else {
                            print("App checks passed")
                            exit(0)
                        }
                    }
                }
            }
        }
        func verifyNativeSearch() {
            Task { @MainActor in
                func wait(_ description: String, for ready: () -> Bool) async {
                    for _ in 0..<200 {
                        if ready() { return }
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    print("Timed out waiting for", description, status, elapsed, duration, message)
                    exit(1)
                }
                action("search")
                guard let field = library.search.currentEditor() as? NSTextView else {
                    fatalError("Search did not focus its editor")
                }
                field.selectAll(nil)
                field.insertText("me at the zo", replacementRange: field.selectedRange())
                await wait("YouTube autocomplete") { !library.suggestions.items.isEmpty }
                capture(library, "live-suggestions")
                clickSuggestion(0)
                await wait("clicked suggestion") { library.showingResults && !library.rows.isEmpty }
                print("Live autocomplete and click to search passed")
                action("search")
                guard let keyboard = library.search.currentEditor() as? NSTextView else { fatalError() }
                keyboard.selectAll(nil)
                keyboard.insertText("me at the zo", replacementRange: keyboard.selectedRange())
                await wait("keyboard suggestions") { !library.suggestions.items.isEmpty }
                let completion = library.suggestions.items[0]
                keyboard.doCommand(by: #selector(NSResponder.moveDown(_:)))
                keyboard.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                precondition(library.search.stringValue == completion && library.suggestions.items.isEmpty)
                await wait("keyboard selection") { library.showingResults && !library.rows.isEmpty }
                print("Live autocomplete and keyboard selection passed")
                action("search")
                guard let field = library.search.currentEditor() as? NSTextView else { fatalError() }
                field.selectAll(nil)
                field.insertText("Me at the zoo Jawed", replacementRange: field.selectedRange())
                field.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                await wait("native search") { library.showingResults && !library.rows.isEmpty }
                precondition(lib.firstResponder === library && library.search.currentEditor() == nil)
                precondition(!video.isVisible && library.rows.allSatisfy { $0.youtube?.video != nil })
                print("Native search results", library.rows.count)
                capture(library, "youtube-results")
                library.activateMusic(enqueue: true)
                precondition(prefs.queue.tracks.last == library.rows.first)
                click(library, library.searchBar.submit.minX - 31, 31, "music:Videos")
                await wait("native video search") { library.showingResults && !library.rows.isEmpty }
                print("Native video results", library.rows.count)
                let clip = "https://music.youtube.com/watch?v=jNQXAC9IVRw"
                // Exercise real resolution and cancellation with two start times of the test clip.
                let start = Track.link(clip)!
                let later = Track.link(clip + "&t=4")!
                library.showResults([start, later])
                library.activateMusic(enqueue: false)
                click(player, 168, 169, "next")
                await wait("search next") { status == .playing && elapsed >= 4 }
                precondition(current?.url == later.url && library.selected.first == 1)
                mediaKeys.handle(.previous)
                await wait("search previous") { status == .playing && elapsed > 0 }
                precondition(current?.url == start.url && library.selected.first == 0)
                mediaKeys.handle(.seek(duration - 1.2))
                await wait("search auto advance") { status == .playing && current?.url == later.url }
                precondition(library.selected.first == 1 && playlist.selected.first == 1)
                print("Native YouTube next, previous, seek and automatic advance passed")
                library.choose("Radio Browser")
                enter(clip)
                stop()
                enter(clip)
                await wait("playback") { status == .playing && elapsed > 1 && spectrum.levels.max()! > 0 }
                print("YouTube", status, elapsed, duration, current!.title)
                precondition(prefs.muted && !video.isVisible && stream != nil && (18...20).contains(duration))
                if !usingHLS { precondition(spectrum.measured && streamSamples?.equalizer.available == true) }
                print(
                    "Native AVPlayer", usingHLS ? "HLS" : "AAC", "EQ samples",
                    streamSamples?.equalizer.available ?? false)
                capture(player, "youtube-bars")
                let firstBars = spectrum.levels
                await wait("moving analyzer") {
                    spectrum.measured && firstBars != spectrum.levels && spectrum.levels.max()! > 0
                }
                let priorWave = spectrum.wave
                await wait("moving waveform") {
                    spectrum.measured && priorWave != spectrum.wave
                        && spectrum.wave.contains { abs($0) > 0.001 }
                }
                click(player, 96, 169, "pause")
                await wait("pause") { status == .paused && spectrum.levels.max() == 0 }
                action("shade")
                resizeMain(width: 613 * prefs.scale)
                player.display()
                let travel = player.seekTravel
                click(player, (travel.lowerBound + travel.upperBound) / 2, 25, "seek")
                try? await Task.sleep(for: .milliseconds(800))
                precondition(abs(elapsed - duration / 2) < 1)
                print("Windowshade seek", status, elapsed)
                action("shade")
                action("play")
                await wait("resume") {
                    status == .playing && elapsed > duration / 2 + 0.5 && spectrum.measured
                }
                print("Measured post-seek audio", elapsed, spectrum.levels.max()!)
                if source?.hls != nil {
                    let audio = stream
                    let samples = streamSamples
                    seek(2)
                    action("video")
                    await wait("native video") {
                        (video.contentView as? VideoView)?.movie.isReadyForDisplay == true
                            && status == .playing
                    }
                    let videoStart = elapsed
                    await wait("playing video") { elapsed > videoStart + 0.6 }
                    guard let view = video.contentView as? VideoView, let picture = view.movie.player else {
                        fatalError()
                    }
                    print("Live video window", video.windowNumber)
                    fflush(stdout)
                    precondition(stream === audio && streamSamples === samples)
                    if !usingHLS {
                        precondition(picture.isMuted && picture !== audio)
                        await wait("video sync and real analyzer") {
                            abs(picture.currentTime().seconds - elapsed) < 0.06 && spectrum.measured
                                && spectrum.levels.max()! > 0.1
                        }
                        print("Video sync error", abs(picture.currentTime().seconds - elapsed))
                        press(view, "pause")
                        await wait("video paused") { picture.rate == 0 && spectrum.levels.max() == 0 }
                        let before = prefs.remaining
                        press(view, "time")
                        precondition(before != prefs.remaining)
                        press(view, "time")
                        press(view, "seek")
                        await wait("video seek") { abs(picture.currentTime().seconds - duration / 2) < 0.1 }
                        press(view, "play")
                        await wait("video resume") {
                            picture.rate > 0 && spectrum.measured && spectrum.levels.max()! > 0.1
                        }
                    }
                    print(
                        "Optional video ready", elapsed, "samples", spectrum.measured, spectrum.levels.max()!)
                    if !spectrum.measured { precondition(spectrum.levels.max() == 0) }
                    action("video")
                    precondition(stream === audio)
                    await wait("audio after video") {
                        status == .playing && !video.isVisible && elapsed > 8 && spectrum.measured
                    }
                }
                prefs.queue.loop = 0
                seek(duration - 1.5)
                await wait("end of clip") { status == .stopped }
                print("Track completion passed. Radio stations", library.stations.count)
                exit(library.stations.isEmpty ? 1 : 0)
            }
        }
    #endif
}
