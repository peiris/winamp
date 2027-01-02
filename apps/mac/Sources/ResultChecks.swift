#if CHECKS
    import AppKit
    import Carbon
    import MediaPlayer

    extension App {
        // Use distinct local copies of the generated audio fixture for deterministic
        // transport checks. The online checks also run the real YouTube resolver.
        func checkResultTransport(_ url: URL) {
            mediaKeys.connect()
            let system = MPRemoteCommandCenter.shared()
            precondition(system.previousTrackCommand.isEnabled && system.nextTrackCommand.isEnabled)
            precondition(system.togglePlayPauseCommand.isEnabled && system.playCommand.isEnabled)
            precondition(system.pauseCommand.isEnabled && system.stopCommand.isEnabled)
            mediaKeys.disconnect()
            precondition(mediaKeys.handle(.toggle) == .noActionableNowPlayingItem)
            let saved = prefs
            let section = library.section
            defer {
                stop()
                prefs = saved
                library.choose(section)
                refresh()
            }
            let sound = try! Data(contentsOf: url)
            let tracks = ["Match C", "Match A", "Omit", "Match B"].enumerated().map { i, title in
                let path = url.deletingLastPathComponent().appendingPathComponent("result-\(i).wav")
                try! sound.write(to: path)
                return Track(path, title: title)
            }
            library.choose("YouTube")
            lib.makeFirstResponder(library)
            library.showResults(tracks)
            precondition(prefs.queue.tracks.isEmpty)
            library.filter = "Match"
            library.sortColumn = "title"
            library.ascending = true
            library.rebuild()
            let order = [tracks[1], tracks[3], tracks[0]].map(\.url)
            precondition(library.rows.map(\.url) == order)
            click(library, library.left + 12, library.top + 24, "row1", count: 2)
            precondition(prefs.queue.tracks.map(\.url) == order && current?.url == order[1])
            click(player, 168, 169, "next")
            precondition(current?.url == order[2] && library.selected.first == 2)
            click(player, 23, 169, "previous")
            precondition(current?.url == order[1] && playlist.selected.first == 1)
            mediaKeys.handle(.pause)
            mediaKeys.handle(.pause)
            precondition(status == .paused)
            mediaKeys.handle(.seek(2))
            precondition(elapsed == 2 && status == .paused)
            mediaKeys.handle(.scan(-5))
            mediaKeys.handle(.endScan)
            precondition(elapsed == 0)
            mediaKeys.handle(.play)
            let ticket = generation
            mediaKeys.handle(.play)
            precondition(status == .playing && generation == ticket)
            checkNowPlaying()
            checkNotch(order)
            action("shuffle")
            mediaKeys.handle(.next)
            precondition(current?.url != order[1])
            mediaKeys.handle(.previous)
            precondition(current?.url == order[1])
            action("shuffle")
            prefs.queue.loop = 2
            next(1, automatic: true)
            precondition(current?.url == order[1])
            prefs.queue.loop = 0
            next(1, automatic: true)
            precondition(current?.url == order[2] && library.selected.first == 2)
            next(1, automatic: true)
            precondition(status == .stopped)
            library.reveal(0)
            click(player, 61, 169, "play")
            precondition(current?.url == order[0])
            // Send function-key events through the app monitor with the text field active.
            lib.makeKeyAndOrderFront(nil)
            lib.makeFirstResponder(library.search)
            func press(_ code: Int, repeated: Bool = false) {
                NSApp.sendEvent(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: .function,
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: lib.windowNumber,
                        context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: repeated,
                        keyCode: UInt16(code))!)
            }
            press(kVK_F9)
            press(kVK_F9, repeated: true)
            precondition(current?.url == order[1])
            press(kVK_F7)
            precondition(current?.url == order[0])
            press(kVK_F8)
            precondition(status == .paused)
            press(kVK_F8)
            precondition(status == .playing)
            mediaKeys.handle(.stop)
            let level = prefs.volume
            press(kVK_F11)
            precondition(prefs.volume == level - 5)
            press(kVK_F12)
            precondition(prefs.volume == level)
            press(kVK_F10)
            precondition(prefs.muted && library.search.currentEditor() != nil)
            lib.makeFirstResponder(library)
            library.selected = IndexSet([0, 2])
            library.perform("playSelection")
            precondition(prefs.queue.tracks.map(\.url) == [order[0], order[2]])
            library.reveal(1)
            library.activateMusic(enqueue: true)
            precondition(prefs.queue.tracks.map(\.url) == [order[0], order[2], order[1]])
            library.showResults(Array(tracks.reversed()))
            precondition(current?.url == order[0] && status == .playing)
            print("Search order, selection, transport, shuffle, repeat, media commands and F7–F12 passed")
        }

        // What macOS is told about the song, for Control Center and everything else that shows it.
        private func checkNowPlaying() {
            let track = current!
            let known = catalog.song(track)
            func info(_ key: String) -> Any? {
                mediaKeys.update()
                return MPNowPlayingInfoCenter.default().nowPlayingInfo?[key]
            }
            func expect(_ title: String, _ artist: String?, _ album: String?) {
                precondition(info(MPMediaItemPropertyTitle) as? String == title)
                precondition(info(MPMediaItemPropertyArtist) as? String == artist)
                precondition(info(MPMediaItemPropertyAlbumTitle) as? String == album)
            }
            mediaKeys.connect()
            defer {
                mediaKeys.disconnect()
                onAir = nil
                catalog.update(track) { $0 = known }
                catalog.forgetArt(track)
            }
            expect(track.title, nil, nil)
            precondition(info(MPMediaItemPropertyArtwork) == nil)
            catalog.update(track) {
                $0.tags[.title] = "Song"
                $0.tags[.artist] = "Artist"
                $0.tags[.album] = "Album"
            }
            expect("Song", "Artist", "Album")
            // Covers load after the song starts.
            catalog.showArt(NSImage(size: NSSize(width: 64, height: 64), flipped: false) { _ in true }, for: track)
            let art = info(MPMediaItemPropertyArtwork) as? MPMediaItemArtwork
            precondition(art?.bounds.size == CGSize(width: 64, height: 64))
            catalog.forgetArt(track)
            precondition(info(MPMediaItemPropertyArtwork) == nil)
            onAir = "Singer - Tune"
            expect("Tune", "Singer", track.title)
            onAir = "Station news"
            expect("Station news", nil, track.title)
            print("Now Playing title, artist, album and cover passed")
        }

        // Starts and ends with the second of three songs playing.
        private func checkNotch(_ order: [URL]) {
            let screen = R(-200, 100, 1512, 982)
            let notched = NotchPlayer.Place(screen: screen, notch: R(463, 1050, 185, 32), menuBar: 32)
            let plain = NotchPlayer.Place(screen: screen, notch: nil, menuBar: 0)
            precondition(plain.height == 24 && !plain.hasNotch)
            for place in [notched, plain] {
                let (closed, open) = (place.frame(place.closed), place.frame(place.open))
                precondition(closed.maxY == screen.maxY && open.maxY == screen.maxY && open.contains(closed.insetBy(dx: 1, dy: 1)))
            }
            let around = notched.frame(notched.closed)
            precondition(around.minX < 463 - 32 && around.maxX > 648 + 32 && around.height == 32)

            notch.update()
            precondition(!notch.isVisible, "The notch player is off until someone turns it on")
            action("notch")
            defer {
                notch.hide()
                prefs.notch = nil
            }
            let card = notch.card
            for place in [notched, plain] {
                notch.show(at: place)
                precondition(notch.isVisible && !notch.isOpen && card.window?.canHide == false)
                card.displayIfNeeded()
                precondition(card.hits.map(\.0) == ["showPlayer"] && card.size == place.closed)
                notch.open(true, animated: false)
                precondition(card.size == place.open)
                let middle = card.w / 2, row = place.height + 113
                click(card, middle, row, "playPause")
                precondition(status == .paused)
                notch.update()
                card.displayIfNeeded()
                notch.update()
                precondition(card.layer?.needsDisplay() == false)
                seek(duration / 4)
                notch.update()
                precondition(card.layer?.needsDisplay() == true, "A paused song shows where it was moved to")
                click(card, middle, row, "playPause")
                precondition(status == .playing)
                click(card, middle + 54, row, "next")
                precondition(current?.url == order[2])
                click(card, middle - 54, row, "previous")
                precondition(current?.url == order[1])
                card.needsDisplay = true
                click(card, middle, place.height + 80, "seek")
                precondition(abs(elapsed - duration / 2) < 0.1 && player.slider == nil)
                notch.open(false, animated: false)
                precondition(card.size == place.closed)
                notch.hide()
            }
            action("stop")
            notch.update()
            precondition(!notch.isVisible)
            playAt(prefs.queue.index)
            print("Notch player placement, opening, transport and seeking passed")
        }
    }
#endif
