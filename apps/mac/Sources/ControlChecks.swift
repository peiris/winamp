#if CHECKS
    import AppKit
    import AVFoundation

    extension App {
        func press(_ view: Surface, _ id: String) {
            view.displayIfNeeded()
            guard let box = view.hits.last(where: { $0.0 == id })?.1 else {
                fatalError("Missing control " + id)
            }
            click(view, box.midX, box.midY, id)
        }

        private func chooseItem(_ command: String) {
            guard let menu = popup.lists.last,
                let i = menu.items.firstIndex(where: { $0.representedObject as? String == command })
            else { fatalError("Missing menu item " + command) }
            menu.select(i)
            let enter = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: main.windowNumber, context: nil, characters: "\r",
                charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
            precondition(popup.key(enter) && !popup.isOpen)
        }

        func checkRadioEQ() {
            let processor = StreamEqualizer()
            var settings = Settings()
            let rate = 44100.0
            for interleaved in [true, false] {
                let format = AVAudioFormat(
                    commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: interleaved)!
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192)!
                buffer.frameLength = 8192
                let channels = buffer.floatChannelData!
                func power(_ hz: Double, _ channel: Int) -> Double {
                    for i in 0..<8192 {
                        let value = Float(0.025 * sin(2 * Double.pi * hz * Double(i) / rate))
                        for c in 0..<2 { channels[c][i * buffer.stride] = value }
                    }
                    processor.configure(settings)
                    processor.prepare(rate: rate, channels: 2)
                    processor.process(buffer.mutableAudioBufferList, frames: 8192)
                    var energy = 0.0
                    for i in 4096..<8192 {
                        let sample = Double(channels[channel][i * buffer.stride])
                        energy += sample * sample
                    }
                    return energy
                }
                settings = Settings()
                let input = SampleWindow()
                let meter = Spectrum()
                func analyzerLevel() -> Float {
                    input.push(buffer.mutableAudioBufferList, frames: 8192, rate: rate)
                    meter.reset()
                    meter.update(input: input)
                    return meter.levels.max()!
                }
                let unity = power(1000, 0)
                let originalLevel = analyzerLevel()
                settings.eq = true
                for (i, hz) in Deck.frequencies.enumerated() {
                    settings.gains[i + 1] = 6
                    let actual = 10 * log10(power(Double(hz), 0) / unity)
                    precondition(abs(actual - 6) < 0.25, "Radio band \(i) gain \(actual)")
                    settings.gains[i + 1] = 0
                }
                settings.gains[0] = -6
                precondition(abs(10 * log10(power(1000, 1) / unity) + 6) < 0.02)
                precondition(abs((analyzerLevel() - originalLevel) * 60 + 6) < 0.02)
                settings.eq = false
                settings.balance = -1
                precondition(power(1000, 1) == 0 && power(1000, 0) == unity)
                settings.balance = 1
                precondition(power(1000, 0) == 0 && power(1000, 1) == unity)
            }
            print(
                "Radio EQ signal gain, measured analyzer response, bypass and balance passed for planar and interleaved stereo"
            )
        }

        private func checkThemes() {
            let saved = (prefs, elapsed, duration, status, spectrum, message, messageUntil)
            defer {
                (prefs, elapsed, duration, status, spectrum, message, messageUntil) = saved
                configureWindows()
            }
            let order = SkinTheme.order
            precondition(order.count == 38 && Set(SkinTheme.all.map(\.name)).count == order.count)
            precondition(SkinTheme.all[7].name == "Grapes" && SkinTheme.all[9].name == "HaXb0x")
            for theme in SkinTheme.all.dropFirst(6) {
                precondition(SkinPart.allCases.allSatisfy { theme.tone($0) != nil }, theme.name)
            }
            press(player, "tab2")
            press(player, "themePrevious")
            precondition(prefs.theme == order.last!)
            press(player, "themeNext")
            precondition(prefs.theme == 0)
            dragThumb(player, endY: 301)
            player.displayIfNeeded()
            precondition(player.hits.contains { $0.0 == "theme" + String(order.last!) } && prefs.theme == 0)
            dragThumb(player, endY: 194.5)
            player.displayIfNeeded()
            let second = "theme" + String(order[1])
            let rect = player.hits.first { $0.0 == second }!.1
            click(player, rect.midX, rect.midY, second, count: 2)
            precondition(prefs.theme == order[1])
            precondition(player.themes.key(115) && prefs.theme == 0)
            press(player, "themeSwitch")
            precondition(prefs.theme == 0)
            prefs.gains = [0, -2, 0, 1, 2, 2, 2, 1, 0, 1, 0]
            status = .playing
            elapsed = 78
            duration = 230
            spectrum = Spectrum()
            previewSpectrum()
            messageUntil = .distantFuture
            var palettes = Set<[Int]>()
            for i in order {
                let theme = SkinTheme.all[i]
                message = theme.name
                let id = "theme" + String(i)
                player.displayIfNeeded()
                if !player.hits.contains(where: { $0.0 == id }) { press(player, "down") }
                press(player, id)
                precondition(prefs.theme == i && player.themes.selection == i && SkinTheme.current === theme)
                precondition(library.search.textColor == NSColor.lcdInk)
                precondition(windows.allSatisfy { $0.contentView?.layer?.filters?.isEmpty != false })
                let signature = [
                    theme.rgb(0x1a3872, .display), theme.rgb(0xdce2ec), theme.rgb(0xffffff, .digits),
                    theme.rgb(0xcbd2df, .shelf),
                ]
                precondition(palettes.insert(signature).inserted, theme.name)
                if i == 7 {
                    press(player, "down")
                    press(player, "down")
                    capture(player, "grapes")
                    press(player, "up")
                    press(player, "up")
                }
                if CommandLine.arguments.contains("--previews") {
                    player.configTab = 0
                    player.needsDisplay = true
                    capture(player, "theme-\(i)")
                    player.configTab = 2
                    player.needsDisplay = true
                    capture(library, "library-theme-\(i)")
                }
            }
            press(player, "themeNext")
            precondition(prefs.theme == 0)
            if CommandLine.arguments.contains("--previews") {
                try! JSONEncoder().encode(SkinTheme.all.map(\.name)).write(
                    to: URL(fileURLWithPath: ".build/theme-names.json"))
            }
            print(
                "Single-click theme changes, keyboard, cycling, scrolling and distinct palettes passed for",
                palettes.count, "themes")
        }

        private func checkSkins() {
            let files = FileManager.default
            let source = URL(fileURLWithPath: ".build/skin-source")
            let folder = source.appendingPathComponent("My [test] (1)")
            let package = source.appendingPathComponent("Check.wampskin")
            defer {
                for url in [source, skins.folder] { try? files.removeItem(at: url) }
                selectSkin(nil)
            }
            for url in [source, skins.folder] { try? files.removeItem(at: url) }
            try! files.createDirectory(
                at: folder.appendingPathComponent("art"), withIntermediateDirectories: true)
            func write(_ text: String, _ url: URL) { try! Data(text.utf8).write(to: url) }
            write(
                """
                {"name": "Check", "colors": {"case": "#204060", "display": "#F0F0F0"},
                 "art": {"transport.play": "art/play.svg", "dimple": "none", "cap.add": "art/play.svg"}}
                """, folder.appendingPathComponent("skin.json"))
            write(
                "<svg xmlns='http://www.w3.org/2000/svg' width='29' height='29'><rect width='29' height='29' fill='#f00'/></svg>",
                folder.appendingPathComponent("art/play.svg"))
            write("unlisted", folder.appendingPathComponent("extra.txt"))
            let zip = Process()
            zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            zip.arguments = ["-c", "-k", "--keepParent", folder.path, package.path]
            try! zip.run()
            zip.waitUntilExit()
            install(package)
            let theme = SkinTheme.current
            precondition(theme.name == "Check" && prefs.skin == "Check")
            precondition(prefs.theme == SkinTheme.builtIn.count && SkinTheme.order[1] == prefs.theme)
            precondition(theme.rgb(0xcbd2df) == 0x204060 && theme.rgb(0xffffff, .digits) == 0)
            let installed = theme.folder!
            precondition(
                !files.fileExists(atPath: installed.appendingPathComponent("extra.txt").path))
            playlist.needsDisplay = true
            playlist.displayIfNeeded()
            press(playlist, "Add")
            precondition(popup.isOpen)
            popup.close()
            inspector.toggle()
            player.needsDisplay = true
            player.displayIfNeeded()
            let part = player.marks.first { $0.art == "transport.play" }!
            let hover = NSEvent.mouseEvent(
                with: .mouseMoved,
                location: player.convert(P(x: part.rect.midX, y: part.rect.midY), to: nil),
                modifierFlags: [], timestamp: 0, windowNumber: main.windowNumber, context: nil,
                eventNumber: 0, clickCount: 0, pressure: 0)!
            precondition(!inspector.handle(hover))
            capture(player, "skin")
            precondition(
                inspector.describe(part, in: player).contains("\"transport.play\", or \"transport\""))
            inspector.toggle()
            write("{", installed.appendingPathComponent("skin.json"))
            skinsChanged()
            precondition(SkinTheme.current.name == "Check" && message.hasPrefix("Skin: skin.json"))
            for image in ["../a.png", "/a.png", "art/../../a.png", ".a.png", "a.txt"] {
                let text = "{\"name\": \"A\", \"art\": {\"player\": \"\(image)\"}}"
                precondition((try? SkinFile(Data(text.utf8))) == nil, image)
            }
            checkLayout(installed)
            checkSkinPowers(source)
            print("Skin install, artwork, part names, layout and unfinished edits passed")
        }

        private func checkLayout(_ folder: URL) {
            let saved = prefs
            let before = main.logicalSize
            defer {
                prefs = saved
                updateEQ()
                refresh()
            }
            let text = """
                {"name": "Check", "layout": {"size": [300, 200], "parts": {
                 "transport.play": [10, 10, 20, 20], "key.mute": [40, 10, 20, 20], "windowKey.shade": [70, 10, 10, 10],
                 "volume": [10, 40, 100, 10], "equalizer": {"frame": [10, 60, 100, 60], "thumb": [6, 10]},
                 "title": [120, 10, 100, 12], "clock": [120, 30, 60, 14], "spectrum": {"frame": [120, 50, 80, 40], "style": "fan"},
                 "list": {"frame": [120, 100, 150, 60], "row": 12}}}}
                """
            try! Data(text.utf8).write(to: folder.appendingPathComponent("skin.json"))
            skinsChanged()
            precondition(main.logicalSize == NSSize(width: 300, height: 200) && player.skinLayout != nil)
            prefs.queue.tracks = (0..<9).map { Track(URL(fileURLWithPath: "/layout-\($0).wav")) }
            refresh()
            click(player, 105, 45, "volume")
            precondition(prefs.volume == 100)
            for (y, gain) in [(62.0, 12.0), (118, -12), (90, 0)] {
                click(player, 35, y, "band3")
                precondition(prefs.gains[3] == gain, "Layout gain \(prefs.gains[3])")
            }
            press(player, "mute")
            precondition(prefs.muted != saved.muted)
            press(player, "down")
            precondition(player.queueOffset == 1)
            press(player, "queue:3")
            precondition(playlist.selected == [3])
            press(player, "shade")
            precondition(player.shaded && main.logicalSize == NSSize(width: 425, height: 30))
            press(player, "shade")
            precondition(!player.shaded && main.logicalSize == NSSize(width: 300, height: 200))
            for part in ["\"nope\": 1", "\"seek\": [301, 0, 90, 9]"] {
                let file = try? SkinFile(
                    Data("{\"name\": \"A\", \"layout\": {\"size\": [300, 200], \"parts\": {\(part)}}}".utf8))
                precondition(part.hasPrefix("\"nope") ? file?.warnings.count == 1 : file == nil)
            }
            checkPlayButton(folder)
            selectSkin(nil)
            precondition(main.logicalSize == before && player.skinLayout == nil)
            playlist.selected = []
        }

        private func checkPlayButton(_ folder: URL) {
            defer { status = .stopped }
            for (skin, id) in [
                ("\"onePlayButton\": true", "playPause"),
                ("\"layout\": {\"size\": [300, 200], \"parts\": {\"transport.playPause\": [80, 155, 30, 30]}}", "playPause"),
                (
                    "\"layout\": {\"size\": [300, 200], \"parts\": {\"button.a\": {\"frame\": [80, 155, 30, 30], \"action\": \"playPause\"}}}",
                    "button.a"
                ),
            ] {
                try! Data("{\"name\": \"Check\", \(skin)}".utf8).write(to: folder.appendingPathComponent("skin.json"))
                skinsChanged()
                status = .playing
                click(player, 95, 170, id)
                precondition(status == .paused)
                let point = player.convert(P(x: 95, y: 170), to: nil)
                func send(_ type: NSEvent.EventType) -> NSEvent {
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [], timestamp: 0,
                        windowNumber: main.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                }
                player.mouseDown(with: send(.leftMouseDown))
                RunLoop.main.run(until: Date() + 0.7)
                precondition(status == .stopped, "Holding \(id) did not stop")
                player.mouseUp(with: send(.leftMouseUp))
                precondition(status == .stopped, "Letting go of \(id) played again")
            }
        }

        // A sheet of plain cells stands in for each picture of a classic skin.
        private func classicSheet(_ width: Int, _ height: Int) -> Data {
            let image = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)!
            for y in 0..<height {
                for x in 0..<width {
                    image.bitmapData![y * image.bytesPerRow + x * 3 + (x / 9 % 2 == y / 9 % 2 ? 0 : 2)] = 255
                }
            }
            return image.representation(using: .bmp, properties: [:])!
        }
        private func install(_ package: URL) {
            receive([package], replace: true)
            let end = Date() + 30
            while skins.waiting > 0 && end > Date() { RunLoop.main.run(until: Date() + 0.01) }
            precondition(skins.waiting == 0, "\(package.lastPathComponent) never finished installing")
        }
        private func zip(_ folder: URL, _ package: URL) {
            try? FileManager.default.removeItem(at: package)
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            task.arguments = ["-c", "-k", folder.path, package.path]
            try! task.run()
            task.waitUntilExit()
        }

        private func checkSkinPowers(_ source: URL) {
            let saved = prefs
            let sizes = windows.map(\.logicalSize)
            defer {
                prefs = saved
                updateEQ()
                refresh()
            }
            func write(_ data: Data, _ path: String) {
                let url = source.appendingPathComponent(path)
                try! FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try! data.write(to: url)
            }
            func text(_ text: String, _ path: String) { write(Data(text.utf8), path) }
            write(
                try! Data(contentsOf: URL(fileURLWithPath: "/System/Library/Sounds/Tink.aiff")),
                "all/tink.aiff")
            text(
                "<svg xmlns='http://www.w3.org/2000/svg' width='10' height='40'><rect width='10' height='10' fill='#f00'/><rect y='30' width='10' height='10' fill='#0f0'/></svg>",
                "all/strip.svg")
            text(
                """
                draw("canvas.a", (g, w, h) => g.color("#00FF00").rect(0, 0, w, h));
                player.on("click", "button.go", () => { part("text.a").text("clicked"); player.do("mute"); });
                part("picture.b").move(200, 20);
                try { fetch("https://example.com") } catch (e) { part("text.b").text(e.name) }
                player.do("open");
                """, "all/skin.js")
            text(
                """
                {"name": "Powers", "script": "skin.js", "sounds": {"click": "tink.aiff"},
                 "art": {"picture.a": {"image": "strip.svg", "frames": 4, "follow": "volume"}, "picture.b": {"image": "strip.svg", "spin": 90},
                         "menu": "strip.svg", "frame": "strip.svg"},
                 "layout": {"size": [300, 200], "resize": "both", "min": [200, 150], "drawer": 50, "parts": {
                  "picture.a": [10, 10, 20, 20], "picture.b": [40, 10, 20, 20], "canvas.a": [70, 10, 20, 20],
                  "button.go": {"frame": [10, 40, 40, 20], "action": "shuffle"}, "text.a": [60, 40, 80, 12], "text.b": [60, 60, 80, 12],
                  "volume": {"frame": [280, 10, 10, 100], "vertical": true, "thumb": [10, 10], "anchor": "right"},
                  "band.1": [10, 205, 10, 40]}},
                 "windows": {
                  "playlist": {"size": [320, 180], "resize": "both", "parts": {"list": {"frame": [10, 10, 300, 100], "anchor": "left right top bottom"}, "cap.add": [10, 150, 40, 15]}},
                  "library": {"size": [500, 300], "parts": {"list": [160, 40, 320, 200], "sidebar": [10, 10, 140, 230], "search": [160, 10, 320, 19]}},
                  "video": {"frame": [20, 10, 10, 10]}, "dialog": {"frame": [20, 10, 10, 10]}}}
                """, "all/skin.json")
            zip(source.appendingPathComponent("all"), source.appendingPathComponent("Powers.wampskin"))
            install(source.appendingPathComponent("Powers.wampskin"))
            precondition(SkinTheme.current.name == "Powers" && script != nil && script!.problem != nil)
            func expect(_ a: R, _ b: R) {
                precondition(
                    b.insetBy(dx: -0.01, dy: -0.01).contains(a) && abs(a.width - b.width) < 0.01, "\(a) \(b)")
            }
            func pixel(_ view: Surface, _ x: CGFloat, _ y: CGFloat) -> NSColor {
                let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: image)
                let scale = CGFloat(image.pixelsWide) / view.bounds.width
                return image.colorAt(
                    x: Int((x - view.bounds.minX) * scale), y: Int((y - view.bounds.minY) * scale))!
                    .usingColorSpace(.sRGB)!
            }
            prefs.showEQ = false
            resizeMain()
            precondition(main.logicalSize == NSSize(width: 300, height: 200))
            script!.tick([player])
            precondition(pixel(player, 80, 20).greenComponent > 0.8)
            click(player, 285, 15, "volume")
            precondition(prefs.volume == 100 && pixel(player, 20, 20).greenComponent > 0.8)
            click(player, 285, 105, "volume")
            precondition(prefs.volume == 0 && pixel(player, 20, 20).redComponent > 0.8)
            precondition(player.skinLayout!.part("picture.b")!.frame.minX == 200)
            precondition(player.skinLayout!.part("text.b")!.text == "ReferenceError")
            let state = (prefs.queue.shuffle, prefs.muted)
            press(player, "button.go")
            RunLoop.main.run(until: Date() + 0.05)
            precondition(prefs.queue.shuffle != state.0 && prefs.muted != state.1)
            precondition(player.skinLayout!.part("text.a")!.text == "clicked")
            resizeLayout(player, NSSize(width: 360, height: 100))
            precondition(main.logicalSize == NSSize(width: 360, height: 150))
            expect(player.skinLayout!.part("volume")!.frame, R(340, 10, 10, 100))
            skinAction("drawer", from: player)
            precondition(prefs.showEQ && main.logicalSize.height == 250)
            click(player, 15, 210, "band1")
            precondition(prefs.gains[1] == 12)
            skinAction("drawer", from: player)
            precondition(main.logicalSize == NSSize(width: 360, height: 150))
            precondition(
                list.logicalSize == NSSize(width: 320, height: 180) && playlist.left == 10,
                "\(list.logicalSize) \(playlist.left)")
            list.resize(NSSize(width: 420, height: 280))
            expect(playlist.skinLayout!.part("list")!.frame, R(10, 10, 400, 200))
            playlist.display()
            press(playlist, "Add")
            precondition(popup.isOpen)
            popup.close()
            precondition(lib.logicalSize == NSSize(width: 500, height: 300) && library.left == 160)
            expect(library.searchBar.bounds, R(160, 10, 320, 19))
            let dialog = PlayerDialog("Check", text: "Frame")
            precondition(dialog.skinMargins.top == 20)
            precondition(!MenuList(menu: menu("Help"), limit: NSSize(width: 300, height: 300)).isOpaque)

            text("while (true) {}", "all/skin.js")
            zip(source.appendingPathComponent("all"), source.appendingPathComponent("Powers.wampskin"))
            let start = Date()
            install(source.appendingPathComponent("Powers.wampskin"))
            precondition(-start.timeIntervalSinceNow < 3 && script!.problem!.contains("terminated"))

            for (name, width, height) in [
                ("MAIN", 275, 116), ("CBUTTONS", 136, 36), ("TITLEBAR", 344, 87), ("SHUFREP", 92, 85),
                ("POSBAR", 307, 10), ("VOLUME", 68, 433), ("NUMBERS", 99, 13), ("TEXT", 155, 74),
                ("EQMAIN", 275, 315), ("PLEDIT", 280, 186), ("GEN", 194, 109),
            ] { write(classicSheet(width, height), "old/\(name).BMP") }
            text("[Text]\nNormal=#00FF00\nNormalBG=#000000\n", "old/PLEDIT.TXT")
            zip(source.appendingPathComponent("old"), source.appendingPathComponent("Old Skin.wsz"))
            install(source.appendingPathComponent("Old Skin.wsz"))
            precondition(
                SkinTheme.current.name == "Old Skin" && abs(main.logicalSize.height - 174) < 0.01)
            precondition(SkinTheme.current.rgb(0x1c3d7d, .list) == 0)
            click(player, 172 * 1.5, 63 * 1.5, "volume")
            precondition(prefs.volume == 100)
            for view in [player, playlist, library] as [Surface] { view.display() }

            text(
                """
                <WinampAbstractionLayer><skininfo><name>Modern Check</name></skininfo><include file="XML\\parts.xml"/>
                <container id="main"><layout id="normal" w="300" h="120">
                <layer image="back" x="0" y="0" w="0" h="0" relatw="1" relath="1"/>
                <group id="keys" x="-60" y="10" relatx="1"/><slider action="VOLUME" thumb="back" x="10" y="60" w="100" h="9"/>
                <text display="songname" x="10" y="80" w="200" h="12"/></layout></container>
                <container id="eq"><layout id="normal" w="320" h="90"><layer image="back" x="0" y="0" w="320" h="90"/>
                <slider action="EQ_BAND" param="1" orientation="vertical" thumb="back" x="10" y="10" w="8" h="60"/>
                <button id="c" action="CLOSE" image="back" x="300" y="5"/></layout></container>
                <gammaset id="Night"><gammagroup id="g" value="-4096,0,0"/></gammaset>
                <gammaset id="- Default"><gammagroup id="g" value="0,0,0" boost="1"/></gammaset></WinampAbstractionLayer>
                """, "modern/skin.xml")
            text(
                """
                <elements><bitmap id="back" file="Art\\a.png" x="0" y="0" w="9" h="9"/>
                <color id="wasabi.list.background" value="0,0,0" gammagroup="g"/>
                <color id="wasabi.list.text" value="130,130,130"/></elements>
                <groupdef id="keys" w="50" h="20"><button id="p" action="PLAY" image="back" x="0" y="0"/><!-- <broken --> </groupdef>
                """, "modern/xml/parts.xml")
            write(
                NSBitmapImageRep(data: classicSheet(18, 18))!.representation(using: .png, properties: [:])!,
                "modern/art/A.PNG")
            zip(source.appendingPathComponent("modern"), source.appendingPathComponent("Modern.wal"))
            install(source.appendingPathComponent("Modern.wal"))
            precondition(SkinTheme.current.name == "Modern Check" && main.logicalSize.width == 320)
            precondition(SkinTheme.current.rgb(0x1c3d7d, .list) == 0x808080)
            precondition(SkinTheme.current.rgb(0xffffff, .listInk) == 0)
            expect(player.skinPlan!.part("band.1")!.frame, R(10, 130, 8, 60))
            precondition(player.skinPlan!.parts.filter { $0.action == "close" }.isEmpty)
            let play = player.skinLayout!.parts.first { $0.action == "play" }!
            expect(play.frame, R(240, 10, 9, 9))
            prefs.showEQ = saved.showEQ
            selectSkin(nil)
            precondition(windows.map(\.logicalSize) == sizes, "\(windows.map(\.logicalSize)) \(sizes)")
            print(
                "Skin windows, resizing, motion, sounds, scripts, time limit and old skin imports passed"
            )
        }

        func checkSubwindows() {
            checkRadioEQ()
            let old = prefs
            defer {
                prefs = old
                configureWindows()
                library.choose("Bookmarks")
                playlist.offset = 0
                playlist.selected = []
                resizeMain(width: 425 * prefs.scale)
                refresh()
            }
            press(player, "tab1")
            for id in ["top", "ticker", "time", "hotkeys"] {
                press(player, id)
                if id == "top" { precondition(windows.allSatisfy { $0.level == .floating }) }
                if id == "ticker" { precondition(!prefs.scrollTitle) }
                if id == "time" { precondition(prefs.remaining) }
                if id == "hotkeys" { precondition(!prefs.globalKeys) }
                press(player, id)
            }
            for i in [0, 1, 3, 2] {
                press(player, "scale\(i)")
                precondition(prefs.scale == [1, 1.25, 1.5, 2][i])
            }
            checkThemes()
            checkSkins()
            press(player, "tab0")
            press(player, "config")
            precondition(!prefs.showEQ)
            press(player, "shade")
            precondition(player.shaded)
            press(player, "mute")
            precondition(prefs.muted)
            press(player, "mute")
            resizeMain(width: 732 * prefs.scale)
            capture(player, "shade-controls")
            press(player, "time")
            precondition(prefs.remaining)
            press(player, "time")
            resizeMain(width: 425 * prefs.scale)
            press(player, "shade")
            press(player, "config")
            precondition(!player.shaded && prefs.showEQ)
            for i in [1, 0] {
                press(player, "visual")
                precondition(prefs.visual == i)
            }
            press(player, "video")
            precondition(video.isVisible && video.contentView === scope)
            if MilkdropView.isAvailable {
                press(scope, "visual")
                precondition(prefs.visual == 1 && !showsMilkdrop)
                for (i, visual) in Self.classics.enumerated() {
                    press(i % 2 == 0 ? player : scope, "visual")
                    precondition(prefs.classic == visual.file, "Clicks don’t reach " + visual.name)
                }
                for (i, scene) in MilkdropScene.all.enumerated() {
                    press(i % 2 == 0 ? player : scope, "visual")
                    precondition(skinVisual == nil && showsMilkdrop && prefs.scene == i, "Clicks don’t reach " + scene.name)
                }
                press(scope, "visual")
                precondition(prefs.visual == 0 && !showsMilkdrop, "Clicks don’t start over, or reach Off")
                action("scene:0")
                action("vis2")
                precondition(prefs.visual == 2 && !showsMilkdrop)
                press(scope, "visual")
                precondition(prefs.visual == 0)
            }
            press(scope, "video")
            precondition(!video.isVisible)
            press(library, "fold:Local Library")
            precondition(library.collapsed.contains("Local Library"))
            press(library, "fold:Local Library")
            for name in [
                "Audio", "Offline", "Most Played", "Recently Added", "Recently Played", "Never Played",
                AppleMusic.section, "Playlists", "YouTube", "Bookmarks",
            ] {
                library.treeOffset = ["Bookmarks", "Playlists"].contains(name) ? library.treeHeight : 0
                press(library, "nav:" + name)
                precondition(library.section == name)
            }
            press(library, "title")
            precondition(library.sortColumn == "title" && library.ascending)
            press(library, "title")
            precondition(!library.ascending)
            press(library, "location")
            precondition(library.sortColumn == "location")
            press(library, "right")
            precondition(library.horizontal == 35)
            press(library, "left")
            precondition(library.horizontal == 0)
            press(library, "down")
            precondition(library.offset == 1)
            press(library, "up")
            precondition(library.offset == 0)
            press(library, "libraryMenu")
            precondition(popup.isOpen)
            popup.close()
            press(library, "ml")
            precondition(!lib.isVisible)
            press(player, "ml")
            library.choose("Bookmarks")
            print("Subwindow, options, themes, visualization and library controls passed")
        }

        func checkPlaylistControls() {
            let saved = prefs
            defer {
                prefs = saved
                playlist.offset = 0
                playlist.selected = []
                library.choose("Bookmarks")
                refresh()
            }
            for id in ["Add", "Rem", "Sel", "Misc", "Manage"] {
                press(playlist, id)
                precondition(popup.isOpen)
                popup.close()
            }
            let previousSize = list.logicalSize
            list.resize(NSSize(width: 425, height: 197))
            let count = playlist.rows.count
            press(playlist, "thumb")
            precondition(playlist.offset == 0)
            press(playlist, "down")
            precondition(playlist.offset == 1)
            press(playlist, "up")
            dragThumb(playlist, endY: playlist.h)
            precondition(playlist.offset == playlist.maxOffset)
            dragThumb(playlist, endY: 0)
            precondition(playlist.offset == 0)
            playlist.moveCursor("end")
            precondition(playlist.offset == playlist.maxOffset)
            playlist.moveCursor("start")
            playlist.selected = []
            precondition(playlist.offset == 0)
            press(playlist, "Sel")
            chooseItem("selectAll")
            precondition(playlist.selected.count == count && library.selected.isEmpty)
            press(playlist, "Sel")
            chooseItem("invert")
            precondition(playlist.selected.isEmpty)
            let first = playlist.rows.first!
            action("reverse")
            precondition(current == first && prefs.queue.index == count - 1)
            action("sortTitle")
            precondition(current == first)
            prefs.queue.tracks = [
                first, first, Track(first.url, title: String(repeating: "Long Title ", count: 16)),
            ]
            prefs.queue.select(0)
            refresh()
            playlist.scrollColumns(35)
            precondition(playlist.horizontal > 0)
            playlist.scrollColumns(-35)
            list.resize(previousSize)
            library.choose("Playlists")
            press(library, "row1")
            press(library, "remove")
            precondition(prefs.queue.tracks.count == 2 && prefs.queue.tracks.first == first)
            press(playlist, "row0")
            press(playlist, "Rem")
            chooseItem("delete")
            precondition(prefs.queue.tracks.count == 1 && prefs.queue.tracks.first != first)
            prefs.queue.tracks = (1...6).map { Track(URL(fileURLWithPath: "/missing-\($0).wav")) }
            prefs.queue.tracks[1] = Track(Bundle.main.bundleURL, title: "Present")
            prefs.queue.select(0)
            refresh()
            playlist.selected = [1, 3, 4]
            action("crop")
            precondition(playlist.selected == [0, 1, 2] && playlist.rows.count == 3)
            playlist.selected = [0]
            prefs.queue.tracks.insert(prefs.queue.tracks[2], at: 0)
            refresh()
            playlist.selected = [1]
            removeMissing()
            precondition(playlist.selectedTracks.map(\.title) == ["Present"])
            let recent = (1...3).map { Track(URL(fileURLWithPath: "/recent-\($0).wav")) }
            prefs.recent = recent
            library.choose("Recently Played")
            library.reveal(2)
            prefs.recent = [recent[2], recent[0], recent[1]]
            refresh()
            precondition(library.selectedTracks == [recent[2]])
            for (id, window) in [("ml", lib), ("pl", list)] {
                let visible = window.isVisible
                if !visible { action(id) }
                window.orderOut(nil)
                action(id)
                precondition(window.isVisible && (id == "ml" ? prefs.showLibrary : prefs.showPlaylist))
                if !visible { action(id) }
            }
            print("Playlist menus, selection, independent duplicate removal and scrolling passed")
        }

        func checkEqualizer(_ audio: Deck) {
            let saved = prefs
            defer {
                prefs = saved
                updateEQ()
                messageUntil = .distantPast
            }
            let x = player.eqLeft
            click(player, x + 30, 259, "eq")
            precondition(!prefs.eq && audio.equalizer.bands.allSatisfy(\.bypass))
            click(player, 239, 67, "eq")
            precondition(prefs.eq && !audio.equalizer.bands.contains(where: \.bypass))
            press(player, "autoEQ")
            precondition(prefs.autoEQ)
            for i in 0...10 {
                let cx = x + (i == 0 ? 106 : 168.5 + CGFloat(i - 1) * 21.5)
                for gain in [12, -12, 0] {
                    click(player, cx, gain == 12 ? 210 : 280, "band\(i)", count: gain == 0 ? 2 : 1)
                    let actual = i == 0 ? audio.equalizer.globalGain : audio.equalizer.bands[i - 1].gain
                    precondition(abs(actual - Float(gain)) < 0.01, "EQ band \(i): \(actual) vs \(gain)")
                    if i > 0 {
                        precondition(
                            abs(audio.equalizer.bands[i - 1].frequency - Deck.frequencies[i - 1]) < 1)
                    }
                }
            }
            click(player, x + 106.0, 210, "band0")
            for gain in [12, -12, 0] {
                press(player, "allBands:\(gain)")
                precondition(audio.equalizer.globalGain == 12)
                precondition(audio.equalizer.bands.allSatisfy { abs($0.gain - Float(gain)) < 0.01 })
            }
            press(player, "presets")
            chooseItem("preset:Dance")
            precondition(prefs.gains == presets["Dance"] && prefs.byTrack[current!.location] == prefs.gains)
            press(player, "autoEQ")
            action("preset:Flat")
            press(player, "autoEQ")
            precondition(prefs.gains == presets["Dance"])
            for position in [-1.0, 1.0, 0.0] {
                click(
                    player, player.balanceCenter + (position == 0 ? 11 : 33 * position), 214, "balance",
                    count: position == 0 ? 2 : 1)
                precondition(
                    abs(audio.engine.mainMixerNode.pan - Float(position)) < 0.01,
                    "Mixer pan \(audio.engine.mainMixerNode.pan)")
            }
            precondition(!prefs.crossfade)
            press(player, "cross")
            precondition(prefs.crossfade)
            press(player, "fadeUp")
            precondition(prefs.fadeSeconds == saved.fadeSeconds + 1)
            press(player, "fadeDown")
            precondition(prefs.fadeSeconds == saved.fadeSeconds)
            capture(player, "eq-active")
            press(player, "cross")
            player.displayIfNeeded()
            precondition(!player.hits.contains(where: { $0.0 == "fadeUp" || $0.0 == "fadeDown" }))
            print("EQ engine, preamp, ten bands, reset, Auto, presets, balance and crossfade controls passed")
        }

        func checkVideoControls(_ frame: VideoView) {
            press(frame, "doubleVideo")
            precondition(video.preferredSize == VideoView.doubleSize)
            press(frame, "normalVideo")
            precondition(video.preferredSize == VideoView.normalSize)
            frame.displayIfNeeded()
            precondition(frame.movie.frame == frame.screenRect)
            for id in ["time", "external", "normalVideo", "doubleVideo"] {
                precondition(frame.hits.contains { $0.0 == id && frame.footerRect.contains($0.1) })
            }
            print("Video size controls passed")
        }
    }
#endif
