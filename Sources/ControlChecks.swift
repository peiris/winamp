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
                precondition(abs((analyzerLevel() - originalLevel) * 68 + 6) < 0.02)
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
            dragThumb(player, endY: 251)
            player.displayIfNeeded()
            precondition(player.hits.contains { $0.0 == "theme" + String(order.last!) } && prefs.theme == 0)
            dragThumb(player, endY: 162)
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

        func checkSubwindows() {
            checkRadioEQ()
            let old = prefs
            defer {
                prefs = old
                configureWindows()
                library.choose("Bookmarks")
                playlist.offset = 0
                playlist.selected = []
                resizeMain(width: 354 * prefs.scale)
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
                precondition(prefs.scale == [1.25, 1.5625, 1.875, 2.5][i])
            }
            checkThemes()
            press(player, "tab0")
            press(player, "config")
            precondition(!prefs.showEQ)
            press(player, "shade")
            precondition(player.shaded)
            press(player, "mute")
            precondition(prefs.muted)
            press(player, "mute")
            resizeMain(width: 610 * prefs.scale)
            capture(player, "shade-controls")
            press(player, "time")
            precondition(prefs.remaining)
            press(player, "time")
            resizeMain(width: 354 * prefs.scale)
            press(player, "shade")
            press(player, "config")
            precondition(!player.shaded && prefs.showEQ)
            press(player, "video")
            precondition(video.isVisible && video.contentView === scope)
            for i in [1, 2, 0] {
                press(scope, "visual")
                precondition(prefs.visual == i)
            }
            press(scope, "video")
            precondition(!video.isVisible)
            press(library, "fold:Local Library")
            precondition(library.collapsed.contains("Local Library"))
            press(library, "fold:Local Library")
            for name in [
                "Audio", "Most Played", "Recently Added", "Recently Played", "Never Played", "Playlists",
                "YouTube", "Bookmarks",
            ] {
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
            list.resize(NSSize(width: 354, height: 164))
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
            click(player, x + 25, 216, "eq")
            precondition(!prefs.eq && audio.equalizer.bypass)
            click(player, 199, 56, "eq")
            precondition(prefs.eq && !audio.equalizer.bypass)
            press(player, "autoEQ")
            precondition(prefs.autoEQ)
            for i in 0...10 {
                let cx = x + (i == 0 ? 88.5 : 140.5 + CGFloat(i - 1) * 18)
                for gain in [12, -12, 0] {
                    click(player, cx, gain == 12 ? 175 : 233, "band\(i)", count: gain == 0 ? 2 : 1)
                    let actual = i == 0 ? audio.equalizer.globalGain : audio.equalizer.bands[i - 1].gain
                    precondition(abs(actual - Float(gain)) < 0.01, "EQ band \(i): \(actual) vs \(gain)")
                    if i > 0 {
                        precondition(
                            abs(audio.equalizer.bands[i - 1].frequency - Deck.frequencies[i - 1]) < 1)
                    }
                }
            }
            click(player, x + 88.5, 175, "band0")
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
                    player, player.balanceCenter + (position == 0 ? 11 : 27 * position), 178, "balance",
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
