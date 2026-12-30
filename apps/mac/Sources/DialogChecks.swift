#if CHECKS
    import AppKit

    extension App {
        private func inModal(_ block: @escaping () -> Void) {
            let timer = Timer(timeInterval: 0.075, repeats: false) { _ in block() }
            RunLoop.main.add(timer, forMode: .modalPanel)
        }

        func dragThumb(_ view: Surface, endY: CGFloat) {
            view.displayIfNeeded()
            let thumb = view.hits.first { $0.0 == "thumb" }!.1
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
                let point = P(x: thumb.midX, y: type == .leftMouseDown ? thumb.midY : endY)
                let event = NSEvent.mouseEvent(
                    with: type, location: view.convert(point, to: nil), modifierFlags: [],
                    timestamp: 0, windowNumber: view.window!.windowNumber, context: nil,
                    eventNumber: 1, clickCount: 1, pressure: 1)!
                switch type {
                case .leftMouseDown: view.mouseDown(with: event)
                case .leftMouseDragged: view.mouseDragged(with: event)
                default: view.mouseUp(with: event)
                }
            }
        }

        func checkDialogs() {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                UUID().uuidString, isDirectory: true)
            let album = root.appendingPathComponent("Album", isDirectory: true)
            try! FileManager.default.createDirectory(at: album, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            for name in (1...30).map({ "Track " + String($0) + ".mp3" }) + ["Skip.txt", "List.m3u8"] {
                try! Data().write(to: root.appendingPathComponent(name))
            }
            inModal {
                let about = NSApp.modalWindow!.contentView as! PlayerDialog
                self.capture(about, "about")
                precondition(about.hits.map(\.0).filter { $0.hasPrefix("link:") } == ["link:GitHub", "link:winamp.com"])
                self.press(about, "accept")
            }
            action("about")
            let audio = FileDialog(.audio, directory: root)
            precondition(audio.items.count == 32)
            inModal {
                self.click(audio, 60, 92.5, "entry:0", count: 2)
                precondition(audio.directory.lastPathComponent == "Album" && audio.items.isEmpty)
                self.press(audio, "parent")
                self.press(audio, "down")
                precondition(audio.scrollBar?.position == 1)
                self.press(audio, "up")
                let bar = audio.scrollBar!
                self.click(audio, bar.thumb.midX, bar.viewport.maxY - 19, "scroll")
                precondition(audio.scrollBar?.position == bar.page)
                self.dragThumb(audio, endY: audio.h)
                precondition(audio.scrollBar?.position == bar.maximum)
                self.dragThumb(audio, endY: 0)
                self.click(audio, 48, 131, "entry:2")
                self.click(audio, 48, 169, "entry:4", flags: .shift)
                self.click(audio, 48, 150, "entry:3", flags: .command)
                self.capture(audio, "open-files")
                self.press(audio, "accept")
            }
            precondition(
                audio.run() && audio.urls.map(\.lastPathComponent) == ["Track 1.mp3", "Track 3.mp3"])
            let folders = FileDialog(.folders, append: true, directory: root)
            precondition(folders.items.count == 1)
            inModal {
                self.press(folders, "entry:0")
                self.press(folders, "accept")
            }
            precondition(folders.run() && folders.urls.first?.hasDirectoryPath == true)
            let playlist = FileDialog(.playlists, directory: root)
            precondition(playlist.items.count == 2)
            inModal {
                self.click(playlist, 48, 111.5, "entry:1", count: 2)
            }
            precondition(playlist.run() && playlist.urls.first?.lastPathComponent == "List.m3u8")

            let save = FileDialog(.save, directory: root)
            inModal {
                self.capture(save, "save-playlist")
                save.filename.stringValue = "List.m3u8"
                self.inModal {
                    let confirm = NSApp.modalWindow!.contentView as! PlayerDialog
                    self.capture(confirm, "replace-playlist")
                    self.press(confirm, "secondary")
                }
                self.press(save, "accept")
                precondition(save.urls.isEmpty)
                save.filename.stringValue = "New playlist"
                self.press(save, "accept")
            }
            precondition(
                save.run() && save.urls.first?.lastPathComponent == "New playlist.m3u8" && !save.replacing)
            let replacement = root.appendingPathComponent("List.m3u8")
            precondition((try? Data(contentsOf: replacement))?.isEmpty == true)
            inModal {
                let panel = NSApp.modalWindow!.contentView as! FileDialog
                precondition(panel.directory.standardizedFileURL == root.standardizedFileURL)
                panel.filename.stringValue = "List.m3u8"
                self.inModal { self.press(NSApp.modalWindow!.contentView as! PlayerDialog, "accept") }
                self.press(panel, "accept")
            }
            savePlaylist()
            precondition(
                (try? String(contentsOf: replacement, encoding: .utf8)) == Playlist.write(prefs.queue.tracks))
            let originalScale = prefs.scale
            for (index, zoom) in Settings.scales.enumerated() {
                prefs.scale = zoom
                let open = FileDialog(.audio, directory: root)
                inModal {
                    self.capture(open, "files-" + String(Settings.scalePercentages[index]))
                    precondition((open.window as! AmpWindow).zoomFactor == zoom)
                    precondition(open.bounds.contains(open.location.frame))
                    precondition(open.hits.allSatisfy { open.bounds.contains($0.1) })
                    open.location.stringValue = album.path
                    self.press(open, "go")
                    precondition(open.directory.lastPathComponent == "Album")
                    self.press(open, "secondary")
                }
                precondition(!open.run())
            }
            for zoom in Settings.scales {
                prefs.scale = zoom
                let long = PlayerDialog(
                    "File Info", text: (0..<70).map { "Line " + String($0) }.joined(separator: "\n"))
                inModal {
                    self.capture(long, "long-info")
                    let bar = long.scrollBar!
                    precondition(
                        bar.maximum > 0 && bar.position == 0,
                        "Unexpected initial scroll \(bar.position) at \(zoom)")
                    precondition(!long.hits.contains { $0.0 == "up" })
                    self.press(long, "down")
                    precondition(long.scrollBar!.position > 0)
                    self.dragThumb(long, endY: long.h)
                    precondition(long.scrollBar!.position == bar.maximum)
                    self.capture(long, "long-info-bottom")
                    precondition(!long.hits.contains { $0.0 == "down" })
                    self.press(long, "accept")
                }
                precondition(long.run())
            }
            prefs.scale = originalScale
            print(
                "File filters, multiple selection, folder navigation, replacement cancellation and long dialog scrolling passed"
            )
        }
    }
#endif
