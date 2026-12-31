#if CHECKS
    import AppKit

    extension App {
        private func skin(_ json: String, _ files: [String: String] = [:]) {
            let folder = skins.folder.appendingPathComponent("Drawn")
            try? FileManager.default.removeItem(at: folder)
            try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try! Data(json.utf8).write(to: folder.appendingPathComponent("skin.json"))
            for (name, text) in files { try! Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
            selectSkin("Drawn")
            precondition(SkinTheme.current.name == "Drawn", message)
        }
        private func picture(_ view: NSView, _ size: NSSize, scale: CGFloat = 1) -> NSBitmapImageRep {
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int((size.width * scale).rounded(.up)),
                pixelsHigh: Int((size.height * scale).rounded(.up)), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
            cg.translateBy(x: 0, y: CGFloat(rep.pixelsHigh))
            cg.scaleBy(x: scale, y: -scale)
            cg.translateBy(x: -view.bounds.minX, y: -view.bounds.minY)
            view.draw(view.bounds)
            NSGraphicsContext.restoreGraphicsState()
            return rep
        }
        private func picture(_ view: Surface) -> NSBitmapImageRep { picture(view, view.bounds.size) }
        private func leak(_ rep: NSBitmapImageRep) -> R? {
            var found: R?
            let bytes = rep.bitmapData!
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide where bytes[y * rep.bytesPerRow + x * 4 + 3] > 0 {
                    let pixel = R(CGFloat(x), CGFloat(y), 1, 1)
                    found = found?.union(pixel) ?? pixel
                }
            }
            return found
        }
        private func rgb(_ rep: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat) -> [Int] {
            let at = Int(y) * rep.bytesPerRow + Int(x) * 4
            return (0..<4).map { Int(rep.bitmapData![at + $0]) }
        }

        private func sampleSongs() {
            let folder = URL(fileURLWithPath: "/skin-check")
            prefs.queue.tracks = (0..<30).map { i in
                var track = Track(folder.appendingPathComponent("\(i).mp3"), title: "Artist \(i) - Title \(i)")
                track.duration = Double(100 + i)
                return track
            }
            prefs.queue.select(1)
            prefs.library = prefs.queue.tracks
            prefs.recent = prefs.queue.tracks
            let image = NSImage(size: NSSize(width: 40, height: 40), flipped: false) { r in
                NSColor(srgb: 0xff0000).setFill()
                r.fill()
                return true
            }
            for track in prefs.queue.tracks.dropFirst(2) { catalog.showArt(image, for: track) }
            status = .playing
            duration = 200
            elapsed = 50
            previewSpectrum()
            refresh()
        }

        func checkDrawnSkins() {
            let saved = prefs
            defer {
                prefs = saved
                selectSkin(nil)
            }
            sampleSongs()
            checkBlankSkin()
            checkScriptedParts()
            checkFreeParts()
            checkPictureSkins()
            checkRowLayouts()
            checkMenuAndCard()
            checkVisualizers()
            checkSkinShapes()
            checkSkinMistakes()
            print("Skins can draw every part")
        }

        private func checkBlankSkin() {
            skin(##"{"name": "Drawn"}"##)
            for view in [player, playlist, library, scope] as [Surface] { precondition(leak(picture(view)) != nil) }
            skin(##"{"name": "Drawn", "script": "skin.js"}"##, ["skin.js": ##"draw("*", () => {});"##])
            var leaks = [String]()
            func look(_ name: String, _ view: Surface) {
                view.needsLayout = true
                view.layoutSubtreeIfNeeded()
                defer { precondition(view.drawings.entries.count > 3, "Hardly anything was drawn in " + name) }
                if let area = leak(picture(view)) { leaks.append("\(name) at \(area)") }
            }
            prefs.showEQ = true
            for (volume, repeats, visual) in [(50, 0, 0), (0, 1, 1), (100, 2, 2)] {
                (prefs.volume, prefs.queue.loop, prefs.visual) = (volume, repeats, visual)
                prefs.muted = volume == 0
                prefs.eq = volume > 0
                prefs.queue.shuffle = repeats > 0
                prefs.crossfade = repeats > 0
                for (tab, name) in ["equalizer", "options", "themes"].enumerated() {
                    player.configTab = tab
                    resizeMain(width: 600)
                    player.pressed = ["play", "tab0", "themeNext"][tab]
                    player.hover = ["next", "top", "theme1"][tab]
                    look("player, \(name) \(volume)", player)
                }
                player.configTab = 0
                prefs.showEQ.toggle()
                resizeMain()
                look("player, drawer \(prefs.showEQ)", player)
            }
            (player.pressed, player.hover) = ("", "")
            for state in [Playback.playing, .paused, .stopped, .loading] {
                status = state
                look("player, \(state)", player)
            }
            status = .playing
            player.openHeading = "menu:Play"
            look("player, open heading", player)
            player.openHeading = nil
            player.shaded = true
            for width in [425.0, 600, 860] {
                resizeMain(width: width)
                look("windowshade \(width)", player)
            }
            player.shaded = false
            resizeMain(width: 425)

            playlist.selected = [1, 3]
            playlist.dragIndex = 2
            look("playlist", playlist)
            playlist.dragIndex = nil
            playlist.toggleShade()
            look("playlist windowshade", playlist)
            playlist.toggleShade()
            let queue = prefs.queue.tracks
            prefs.queue.tracks = []
            refresh()
            look("empty playlist", playlist)
            prefs.queue.tracks = queue
            prefs.queue.select(1)
            refresh()

            lib.resize(NSSize(width: 900, height: 520))
            catalog.store.browsing = true
            catalog.store.details = true
            for name in [
                "YouTube", "Radio Browser", "Bookmarks", "Playlists", "Podcasts", "Audio", "Recently Played",
                "Top Rated",
            ] {
                library.choose(name)
                library.selected = [0]
                look("library, " + name, library)
            }
            library.choose("Audio")
            library.sortColumn = "title"
            library.collapsed = ["Playlists", "Local Library"]
            library.hover = "row2"
            library.dragIndex = 1
            look("library, sorted", library)
            library.dragIndex = nil
            library.collapsed = []
            library.choose("YouTube")
            library.search.stringValue = "words"
            library.showResults(prefs.queue.tracks)
            library.suggestions.present(["one", "two"], in: library)
            look("library, suggestions", library)
            library.suggestions.dismiss(in: library)
            library.search.stringValue = ""

            look("visualizer", scope)
            let movie = VideoView(frame: R(0, 0, 614, 378))
            look("video", movie)
            let dialogs: [(String, DialogSurface)] = [
                ("jump", JumpDialog()), ("song", SongDialog([queue[3]])), ("smart list", SmartListDialog(nil)),
                (
                    "message",
                    PlayerDialog(
                        "Check", text: String(repeating: "Line\n", count: 60), inputs: [("A", ""), ("B", "")],
                        secondary: "Cancel", links: [("Site", URL(string: "https://example.com")!)])
                ),
                ("open", FileDialog(.audio, directory: URL(fileURLWithPath: "/System/Library"))),
                ("save", FileDialog(.save, directory: URL(fileURLWithPath: "/System/Library"))),
                ("progress", SkinProgress("Skin", step: "Installing")),
            ]
            for (name, view) in dialogs { look("dialog, " + name, view) }
            notifier.card.track = queue[3]
            _ = notifier.card.fit()
            look("notification", notifier.card)
            for name in ["File", "Options", "Play", "Skins"] {
                let list = MenuList(menu: menu(name), limit: NSSize(width: 400, height: 900))
                list.select(1)
                if let area = leak(picture(list, list.frame.size)) { leaks.append("menu \(name) at \(area)") }
            }
            precondition(leaks.isEmpty, "A skin can’t draw: " + leaks.joined(separator: "\n"))
            print("Nothing is left when a skin draws nothing")
        }

        private func checkScriptedParts() {
            skin(
                ##"{"name": "Drawn", "script": "skin.js", "colors": {"lamp": "#00FF00"}}"##,
                [
                    "skin.js": """
                    let mood = "#0000FF";
                    draw("key.mute", (g, s) => g.color(s.pressed ? "#FF0000" : s.on ? "lamp" : mood).rect(0, 0, s.width, s.height));
                    draw("icon.play", (g, s) => g.color("#FF00FF").rect(0, 0, s.width, s.height));
                    draw(["cap.open", "cap.playlist"], (g, s) => { g.color("#FFFF00").rect(0, 0, s.width, s.height); if (s.name === "cap.open") g.content(); });
                    draw("spectrum", (g, s) => g.color("#00FFFF").rect(0, 0, s.width, player.levels[0] >= 0 ? s.height : 0));
                    draw("thumb.volume", (g, s) => g.color(s.value > 0.5 ? "#FF0000" : "#00FF00").rect(0, 0, s.width, s.height));
                    draw("logo", (g, s) => g.color(s.time > -1 ? "#00FF00" : "#FF0000").rect(0, 0, s.width, s.height));
                    player.on("click", "key.mute", () => { mood = "#FFFFFF"; });
                    if (measure("Winamp", 20) < 40) throw new Error("measure");
                    """
                ])
            precondition(script?.problem == nil, script?.problem ?? "")
            prefs.muted = false
            prefs.volume = 100
            prefs.visual = 0
            status = .stopped
            prefs.showEQ = false
            resizeMain(width: 425)
            func expect(_ x: CGFloat, _ y: CGFloat, _ wanted: [Int], _ note: String) {
                let found = rgb(picture(player), x, y)
                precondition(zip(found, wanted).allSatisfy { abs($0 - $1) < 8 }, "\(note): \(found) not \(wanted)")
            }
            expect(206, 175, [0, 0, 255, 255], "mute")
            prefs.muted = true
            expect(206, 175, [0, 255, 0, 255], "a color by name")
            prefs.muted = false
            player.pressed = "mute"
            expect(206, 175, [255, 0, 0, 255], "pressed")
            player.pressed = ""
            expect(59, 169, [255, 0, 255, 255], "icon")
            expect(48, 160, rgb(picture(player), 48, 160), "face stays")
            expect(355, 133, [255, 255, 0, 255], "cap")
            precondition(rgb(picture(player), 333, 141) != [255, 255, 0, 255], "content() keeps the icon")
            expect(300, 75, [0, 255, 255, 255], "spectrum")
            expect(310, 180, [255, 0, 0, 255], "thumb value")
            prefs.volume = 0
            expect(231, 180, [0, 255, 0, 255], "thumb value")

            _ = picture(player)
            press(player, "mute")
            prefs.muted = false
            script!.tick([player])
            expect(206, 175, [255, 255, 255, 255], "a script variable")
            let names = Set(player.drawings.entries.map(\.name))
            precondition(names.isSuperset(of: ["key.mute", "icon.play", "spectrum", "logo"]))
            let icon = player.drawings.entries.first { $0.name == "icon.play" }!
            precondition(icon.rect.contains(P(x: 59, y: 169)) && icon.rect.width < 20, "\(icon.rect)")
            skin(
                ##"{"name": "Drawn", "script": "skin.js"}"##,
                [
                    "skin.js": """
                    draw(["title", "clock", "spectrum"], (g, s) => { g.color("#400000").rect(0, 0, s.width, s.height); g.content(); });
                    draw("menuIcon", (g, s) => {});
                    draw("key.mute", (g, s) => { g.shadow("#00FF00", 2, 0, 0).color("#FF0000").rect(4, 4, s.width - 8, s.height - 8).shadow().color("#0000FF").rect(4, 4, 4, 4); });
                    """
                ])
            precondition(script?.problem == nil, script?.problem ?? "")
            let words = picture(player)
            func lit(_ r: R) -> Bool {
                stride(from: r.minX, to: r.maxX, by: 1).contains { x in
                    stride(from: r.minY, to: r.maxY, by: 1).contains { rgb(words, x, $0)[2] > 150 }
                }
            }
            precondition(lit(R(20, 99, 200, 16)) && lit(R(60, 66, 50, 20)), "content() keeps the title and the clock")
            precondition(rgb(words, 20, 115)[0] > 40, "and draws behind them")
            for shot in [words, picture(player)] {
                precondition(rgb(shot, 208, 180) == [255, 0, 0, 255] && rgb(shot, 201, 171) == [0, 0, 255, 255], "kept picture")
                precondition(rgb(shot, 198, 176)[1] > 60, "its glow")
            }

            skin(
                ##"{"name": "Drawn", "colors": {"selection": "#1F5C42", "listPlayingText": "#1F5C42", "list": "#FFFFFF"}}"##)
            let row = NSColor.rowInk(selected: true, playing: true).luminance
            precondition(row > 0.8, "The playing song is unreadable when selected")

            skin(
                ##"{"name": "Drawn", "script": "skin.js"}"##,
                ["skin.js": ##"draw("*", (g, s) => { g.color("#FF0000").rect(s.time % 3, 0, 4, 4).text(s.text || "", 0, 0, 8); });"##])
            _ = picture(player)
            _ = picture(playlist)
            let start = CACurrentMediaTime()
            for _ in 0..<10 {
                RunLoop.main.run(until: Date() + 0.032)
                script!.tick([player, playlist])
            }
            let spent = (CACurrentMediaTime() - start - 0.32) / 10
            precondition(spent < 0.025, "A frame took \(spent) s")
            print("Scripted parts, states, colors, live redraws passed,", String(format: "%.1f ms a frame", max(0, spent) * 1000))
        }

        private func checkFreeParts() {
            skin(
                ##"""
                {"name": "Drawn", "script": "skin.js", "layout": {"size": [300, 200], "parts": {
                  "canvas.arm": {"frame": [100, 50, 10, 40], "pivot": [5, 0], "follow": "seek", "turn": [0, 90], "layer": 2},
                  "cover": {"frame": [150, 20, 40, 40], "shape": "circle"},
                  "video": {"frame": [200, 20, 40, 40], "radius": 4, "when": "!hasVideo"},
                  "canvas.pad": [20, 120, 60, 60],
                  "canvas.off": {"frame": [280, 180, 60, 60]},
                  "volume": {"frame": [100, 150, 120, 12], "thumb": [12, 12], "reverse": true},
                  "transport.play": [240, 100, 20, 20]
                }}}
                """##,
                [
                    "skin.js": """
                    let seen = [];
                    draw(["canvas.arm", "canvas.off"], (g, w, h) => g.color("#0000FF").rect(0, 0, w, h));
                    draw("canvas.pad", (g, w, h) => { g.color(seen.length === 5 ? "#00FF00" : "#FF00FF").rect(0, 0, w, h); g.cover(40, 40, 20, 20, 0, 5); });
                    player.on("press", "canvas.pad", (x, y) => { if (x === 10 && y === 10) seen.push("press"); });
                    player.on("drag", "canvas.pad", (x, y, dx, dy) => { if (dx === 20 && dy === 5) seen.push("drag"); });
                    player.on("release", "canvas.pad", (x, y) => { if (x === 30 && y === 15) seen.push("release"); });
                    player.on("click", "canvas.pad", (name, x) => {
                      if (name === "canvas.pad" && x === 30) seen.push("click");
                      part("transport.play").animate({ x: 200, scale: 2 }, 0.1, "out", () => { if (part("transport.play").box.x === 200) seen.push("done"); });
                    });
                    """
                ])
            precondition(script?.problem == nil, script?.problem ?? "")
            prefs.queue.select(3)
            defer { prefs.queue.select(1) }
            func expect(_ x: CGFloat, _ y: CGFloat, _ wanted: [Int], _ note: String) {
                let found = rgb(picture(player), x, y)
                precondition(zip(found, wanted).allSatisfy { abs($0 - $1) < 8 }, "\(note): \(found) not \(wanted)")
            }
            elapsed = 0
            expect(105, 85, [0, 0, 255, 255], "a part at rest")
            elapsed = duration
            expect(70, 50, [0, 0, 255, 255], "a part turned around its pivot")
            precondition(player.hits.last { $0.0 == "canvas.arm" }!.1.contains(P(x: 70, y: 50)), "its click area turns along")
            elapsed = 50
            expect(170, 40, [255, 0, 0, 255], "a cover")
            precondition(rgb(picture(player), 152, 22) != [255, 0, 0, 255], "cut to a circle")
            expect(220, 40, [255, 0, 0, 255], "a cover in place of a video")
            expect(295, 195, [0, 0, 255, 255], "a part that reaches past the edge")
            expect(70, 170, [255, 0, 0, 255], "the cover of another song")

            func pointer(_ x: CGFloat, _ y: CGFloat, _ type: NSEvent.EventType) {
                let event = NSEvent.mouseEvent(
                    with: type, location: player.convert(P(x: x, y: y), to: nil), modifierFlags: [], timestamp: 0,
                    windowNumber: main.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                switch type {
                case .leftMouseDown: player.mouseDown(with: event)
                case .leftMouseDragged: player.mouseDragged(with: event)
                default: player.mouseUp(with: event)
                }
            }
            pointer(30, 130, .leftMouseDown)
            pointer(50, 135, .leftMouseDragged)
            pointer(50, 135, .leftMouseUp)
            let end = Date() + 0.4
            while Date() < end {
                RunLoop.main.run(until: Date() + 0.035)
                script!.tick([player])
            }
            precondition(script?.problem == nil, script?.problem ?? "")
            expect(30, 130, [0, 255, 0, 255], "press, drag, release, click and an animation")
            _ = picture(player)
            pointer(108, 156, .leftMouseDown)
            pointer(108, 156, .leftMouseUp)
            precondition(prefs.volume > 95, "A reversed slider reads \(prefs.volume)")
            print("Parts that turn, cut, animate, answer the pointer and run backwards passed")

            skin(
                ##"""
                {"name": "Drawn", "script": "skin.js", "layout": {"size": [300, 200], "parts": {
                  "key.search": [20, 20, 24, 24], "canvas.words": [60, 20, 40, 40],
                  "text.line": {"frame": [20, 100, 260, 16], "text": "{previousLyric}/{lyric}/{nextLyric}"},
                  "button.later": {"frame": [120, 20, 20, 20], "action": "lyricsLater"},
                  "button.find": {"frame": [160, 20, 20, 20]}
                }}}
                """##,
                [
                    "skin.js": """
                    draw("canvas.words", (g, w, h) => {
                      const next = player.lyrics.find(line => line.time > player.position);
                      const right = player.lyrics.length === 4 && next.text.startsWith("Round") && player.lyric.startsWith("Every");
                      g.color(!right ? "#FF0000" : player.lyricsOffset < 0 ? "#00FF00" : "#0000FF").rect(0, 0, w, h);
                    });
                    player.on("click", "button.find", () => player.search("", "appleMusic"));
                    """
                ])
            defer {
                prefs.lyrics = nil
                if lib.isVisible { action("ml") }
            }
            status = .playing
            lyrics.rehearse()
            script!.tick([player])
            precondition(
                skinText("{previousLyric}/{lyric}/{nextLyric}")
                    == "Turning slowly in the dark/Every window holds a light/Round and round we drift away", lyrics.line())
            expect(80, 40, [0, 0, 255, 255], "lyrics in a script")
            press(player, "button.later")
            precondition(lyrics.shift == -0.25 && message == "Lyrics 0.25 s later", message)
            RunLoop.main.run(until: Date() + 0.04)
            script!.tick([player])
            expect(80, 40, [0, 255, 0, 255], "lyrics moved later")
            if lib.isVisible { action("ml") }
            press(player, "search")
            precondition(lib.isVisible && library.section == "YouTube" && library.search.currentEditor() != nil, "Search button")
            press(player, "button.find")
            RunLoop.main.run(until: Date() + 0.1)
            precondition(library.section == AppleMusic.section, "player.search")
            print("Lyrics and search in skins passed")
        }

        private func checkRowLayouts() {
            let row = """
                {"size": [300, 40], "parts": {
                 "cover": [4, 4, 32, 32], "text.title": {"frame": [44, 4, 160, 16], "text": "{number} {title}"},
                 "picture.mark": {"frame": [220, 4, 8, 8], "when": "current"},
                 "button.go": {"frame": [250, 5, 20, 20], "action": "playRow", "anchor": "right"},
                 "button.drop": {"frame": [275, 5, 20, 20], "action": "removeRow", "anchor": "right"},
                 "stars": [44, 22, 60, 14]}}
                """
            let square = "<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><rect width='8' height='8' fill='#00f'/></svg>"
            let json = """
                {"name": "Drawn", "rows": {"playlist": \(row), "library": \(row), "player": \(row)},
                 "art": {"picture.mark": "a.svg", "button.go": "a.svg", "row:selected": "a.svg", "dropLine": "a.svg"},
                 "layout": {"size": [320, 200], "parts": {"list": [10, 10, 300, 170]}}}
                """
            status = .stopped
            skin(##"{"name": "Drawn", "rows": {"library": {"height": 30}, "playlist": {"height": 28}}}"##)
            precondition(library.rowHeight == 30 && playlist.rowHeight == 28 && SkinTheme.current.rows.isEmpty)
            skin(json, ["a.svg": square])
            list.resize(NSSize(width: 425, height: 318))
            playlist.offset = 0
            playlist.selected = [4]
            playlist.rebuild()
            precondition(playlist.rowHeight == 40 && library.rowHeight == 40)
            let image = picture(playlist)
            let second = playlist.hits.first { $0.0 == "row1" }!.1
            let third = playlist.hits.first { $0.0 == "row2" }!.1
            let chosen = playlist.hits.first { $0.0 == "row4" }!.1
            precondition(second.height == 40)
            precondition(rgb(image, third.minX + 20, third.minY + 20)[0] > 240, "cover")
            precondition(rgb(image, second.minX + 224, second.minY + 8) == [0, 0, 255, 255], "current song mark")
            precondition(rgb(image, third.minX + 224, third.minY + 8) != [0, 0, 255, 255], "other songs have no mark")
            precondition(rgb(image, chosen.minX + 210, chosen.midY) == [0, 0, 255, 255], "selected background")
            let button = playlist.hits.first { $0.0 == "item:2:button.go" }!.1
            precondition(abs(third.maxX - button.maxX - 30) < 0.01, "anchored \(button) in \(third)")
            press(playlist, "item:3:stars:4")
            precondition(catalog.rating(prefs.queue.tracks[3]) == 4)
            let count = prefs.queue.tracks.count, gone = prefs.queue.tracks[2]
            press(playlist, "item:2:button.drop")
            precondition(prefs.queue.tracks.count == count - 1 && !prefs.queue.tracks.contains(gone))
            press(playlist, "row0")
            precondition(playlist.selected == [0])
            library.choose("Recently Played")
            library.display()
            precondition(library.hits.contains { $0.0 == "item:1:button.go" })
            player.display()
            precondition(player.hits.first { $0.0 == "queue:0" }!.1.height == 40)
            press(player, "item:1:stars:2")
            precondition(catalog.rating(prefs.queue.tracks[1]) == 2)
            sampleSongs()
            print("Song rows with covers, texts, buttons and stars passed")
        }

        private func checkMenuAndCard() {
            skin(
                """
                {"name": "Drawn", "script": "skin.js", "menu": {"row": 30, "edge": 10, "text": 40, "separator": 12},
                 "windows": {"notification": {"size": [200, 60], "seconds": 6, "corner": "top center", "enter": "slide", "parts": {
                  "cover": [0, 0, 60, 60], "text.name": {"frame": [64, 4, 100, 14], "text": "{title}"},
                  "button.skip": {"frame": [170, 20, 20, 20], "action": "next", "label": "NEXT"}}}}}
                """,
                [
                    "skin.js": """
                    draw("menu", (g, s) => g.color("#101010").rect(0, 0, s.width, s.height));
                    draw("menuIcon.shuffle", (g, s) => g.color("#FF0000").rect(0, 0, s.width, s.height));
                    draw("menuItem", (g, s) => g.color("#00FF00").rect(0, 0, s.width, s.height));
                    draw("window.notification", (g, s) => g.color("#0000FF").rect(0, 0, s.width, s.height));
                    draw("button.skip", (g, s) => g.color("#00FF00").rect(0, 0, s.width, s.height));
                    """
                ])
            prefs.queue.shuffle = false
            let list = MenuList(menu: menu("Play"), limit: NSSize(width: 500, height: 900))
            let index = list.items.firstIndex { $0.representedObject as? String == "shuffle" }!
            precondition(list.rows[index].height == 30 && list.rows[index].minX == 10 && !list.isOpaque)
            list.select(index)
            let r = list.visibleRow(index)
            let image = picture(list, list.frame.size)
            precondition(rgb(image, 3, 3) == [16, 16, 16, 255], "menu panel")
            precondition(rgb(image, r.minX + 9, r.midY) == [255, 0, 0, 255], "menu icon")
            precondition(rgb(image, r.minX + 26, r.midY) == [0, 255, 0, 255], "highlighted item")

            let card = notifier.card
            card.track = prefs.queue.tracks[3]
            precondition(card.fit() == NSSize(width: 200, height: 60) && card.skinPlan!.seconds == 6)
            precondition(card.skinPlan!.corner == ["top", "center"])
            let shot = picture(card)
            precondition(rgb(shot, 180, 5) == [0, 0, 255, 255] && rgb(shot, 172, 22) == [0, 255, 0, 255])
            precondition(rgb(shot, 30, 30)[0] > 240, "notification cover")
            precondition(card.target(P(x: 180, y: 30)) == "button.skip")
            print("Menus, menu icons and the song notification passed")
        }

        private func checkVisualizers() {
            guard SkinShader.device != nil else { return }
            let shader = """
                float4 visual(float2 uv, constant Sound &sound, texture2d<float> last) {
                    float bar = step(1 - uv.y, band(sound, uv.x));
                    float3 trail = last.sample(smooth, uv).rgb * 0.9;
                    return float4(max(trail, color(sound, uv.y) * bar), 1);
                }
                """
            let list = ##"{"name": "Drawn", "colors": {"spectrum": ["#FF0000", "#FF0000"]}, "visualizers": [{"name": "Bars", "shader": "a.metal"}, "b.metal"]}"##
            skin(list, ["a.metal": shader, "b.metal": "float4 visual(float2 uv, constant Sound &sound, texture2d<float> last) { return float4(0, 0, 1, 1); }"])
            precondition(skinVisual?.name == "Bars" && visualProblem() == nil, visualProblem() ?? "")
            let still = NSBitmapImageRep(cgImage: try! SkinShader.still(skinVisual!, NSSize(width: 200, height: 100)))
            func pixel(_ x: Int, _ y: Int) -> NSColor { still.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)! }
            precondition(pixel(5, 98).redComponent > 0.9 && pixel(5, 98).blueComponent < 0.1, "bars")
            precondition((0..<200).contains { pixel($0, 0).redComponent < 0.1 }, "above the bars")
            showVideo()
            RunLoop.main.run(until: Date() + 0.4)
            precondition(scope.milkdrop != nil, "The visualizer window shows no shader")
            if case .success(let live) = SkinShader.load(skinVisual!) { precondition(!live.isBroken) }
            hideVideo()
            action("nextScene")
            precondition(skinVisual?.name == "b.metal")
            action("nextScene")
            precondition(skinVisual?.name == "Bars")
            action("vis0")
            precondition(skinVisual == nil)
            skin(list, ["a.metal": "\n\nfloat4 visual( { }", "b.metal": shader])
            precondition(visualProblem()?.contains("a.metal line 3") == true, visualProblem() ?? "no problem")
            skin(list, ["a.metal": "#include </etc/passwd>\n" + shader, "b.metal": shader])
            precondition(visualProblem()?.contains("#include") == true)
            print("GPU visualizers, their errors and scene changes passed")
        }

        private func checkSkinShapes() {
            func box(_ path: String, _ wanted: R) {
                let found = SkinShape.path(path)!.boundingBoxOfPath
                precondition(
                    abs(found.minX - wanted.minX) < 0.02 && abs(found.minY - wanted.minY) < 0.02
                        && abs(found.width - wanted.width) < 0.02 && abs(found.height - wanted.height) < 0.02,
                    "\(path) gives \(found)")
            }
            box("M0 0h10v10h-10z", R(0, 0, 10, 10))
            box("M1,1L5-3l2.5.5Z", R(1, -3, 6.5, 4))
            box("M10 5A5 5 0 1 1 0 5A5 5 0 1 1 10 5", R(0, 0, 10, 10))
            box("M10 5a5 5 0 11-10 0a5 5 0 1110 0z", R(0, 0, 10, 10))
            box("M0 0C0 10 10 10 10 0S20-10 20 0", R(0, -7.5, 20, 15))
            box("M0 0Q5 10 10 0T20 0", R(0, -5, 20, 10))
            precondition(SkinShape.path("nonsense")!.isEmpty)
            print("SVG path data passed")
        }

        private func checkPictureSkins() {
            func svg(_ width: Int, _ height: Int, _ body: String) -> String {
                #"<svg xmlns="http://www.w3.org/2000/svg" width="\#(width)" height="\#(height)">\#(body)</svg>"#
            }
            let bands = svg(200, 100, ##"<rect width="200" height="100" fill="#00FF00"/><rect x="50" width="100" height="100" fill="#FF0000"/>"##)
            for fills in [true, false] {
                skin(##"{"name": "Drawn", "art": {"screen": {"image": "bands.svg", "fill": \##(fills)}}}"##, ["bands.svg": bands])
                let rep = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                SkinTheme.current.art["screen"]!.draw(in: R(0, 0, 100, 100))
                NSGraphicsContext.restoreGraphicsState()
                let edge = rgb(rep, 4, 50)
                precondition((edge[0] > edge[1]) == fills, "A filled picture must be cut off, not stretched: \(edge)")
            }
            let pictures = [
                "logo": svg(300, 300, ##"<circle cx="150" cy="150" r="60" fill="#E4002B"/>"##),
                "gray": svg(300, 200, ##"<rect width="300" height="200" fill="#777777"/><rect width="120" height="200" fill="#999999"/>"##),
                "black": svg(300, 200, ##"<rect width="300" height="200" fill="#000000"/>"##),
                "white": svg(300, 200, ##"<rect width="300" height="200" fill="#FFFFFF"/>"##),
                "bright": svg(90, 400, ##"<rect width="90" height="400" fill="#FFE94A"/><rect y="200" width="90" height="200" fill="#FFB0D8"/>"##),
            ]
            for (name, drawing) in pictures {
                let file = skins.folder.appendingPathComponent(name + ".svg")
                let folder = skins.folder.appendingPathComponent("Picture " + name)
                try? FileManager.default.removeItem(at: folder)
                try! Data(drawing.utf8).write(to: file)
                _ = try! SkinMaker.make(file, name: "A \"\(name)\" skin", in: folder)
                precondition((try? SkinMaker.make(file, name: name, in: folder)) == nil, "A skin must not be replaced")
                let loaded = try! SkinLibrary.load(folder)
                precondition(loaded.warnings.isEmpty, loaded.warnings.joined())
                let pairs: [(SkinPart, SkinPart)] = [
                    (.listInk, .list), (.playing, .list), (.selectedInk, .selection), (.digits, .display),
                    (.keyInk, .key), (.menuInk, .menu), (.text, .body),
                ]
                for (ink, surface) in pairs {
                    let front = NSColor(srgb: loaded.theme.rgb(0xffffff, ink))
                    let back = NSColor(srgb: loaded.theme.rgb(surface.entry.reference!, surface))
                    precondition(front.contrast(back) >= 4.4, "\(ink) on \(surface) in \(name) is \(front.contrast(back))")
                }
                try! FileManager.default.removeItem(at: file)
                try! FileManager.default.removeItem(at: folder)
            }
            print("Any picture becomes a readable skin")
        }

        private func checkSkinMistakes() {
            for (json, words) in [
                (##""rows": {"sidebar": {"size": [100, 20], "parts": {}}}"##, "rows can hold"),
                (##""rows": {"playlist": {"size": [100, 400], "parts": {}}}"##, "200 tall"),
                (##""rows": {"playlist": {"size": [100, 40], "parts": {"button.a": {"frame": [0, 0, 9, 9], "action": "nope"}}}}"##, "unknown action"),
                (##""layout": {"size": [100, 40], "parts": {"button.a": {"frame": [0, 0, 9, 9], "action": "playRow"}}}"##, "unknown action"),
                (##""menu": {"row": 500}"##, "menu needs row"),
                (##""visualizers": ["../a.metal"]"##, "visualizer needs"),
                (##""windows": {"notification": {"size": [100, 40], "corner": "middle", "parts": {}}}"##, "corner"),
            ] {
                do {
                    _ = try SkinFile(Data("{\"name\": \"A\", \(json)}".utf8))
                    preconditionFailure("Accepted " + json)
                } catch { precondition(error.localizedDescription.contains(words), error.localizedDescription) }
            }
            skin(##"{"name": "Drawn", "script": "skin.js"}"##, ["skin.js": ##"draw("key.nope", () => {});"##])
            precondition(script?.problem?.contains("key.nope") == true)
            skin(##"{"name": "Drawn", "script": "skin.js"}"##, ["skin.js": ##"draw("player", (g, s) => { g.color("#FF0000").rect(0, 0, 9, 9); s.nope.x; });"##])
            _ = picture(player)
            precondition(script?.problem?.contains("line 1") == true, script?.problem ?? "no problem")
            precondition(rgb(picture(player), 212, 180)[3] == 255, "A broken part keeps the standard look")
            print("Mistakes in skins are reported and leave the player usable")
        }
    }
#endif
