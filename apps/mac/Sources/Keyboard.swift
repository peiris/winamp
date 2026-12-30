import AppKit

// Winamp's Alt is Option on a Mac. Only exact modifier combinations match.
// Keep the keypad separate from the number row used by the equalizer.
enum Shortcuts {
    static let helpPages = [
        (
            "Playback",
            """
            On a Mac, use Option for Alt and Control for Ctrl.
            Z / X / C / V / B    Previous, play, pause, stop, next
            Shift+V    Fade out       Ctrl+V    Stop after this track
            Left / Right    Seek 5 seconds      Up / Down    Volume
            S    Shuffle       R    Repeat       M    Mute       Ctrl+T    Time
            J    Find a track       Ctrl+J    Go to a time
            L    Open files       Shift+L or Insert    Open a folder
            Ctrl+L    Open a URL       Alt+3    Track information
            Ctrl+Alt+B    Bookmark       Ctrl+H    Recently played
            Command+F    Search YouTube
            Shift+Return in search    Add to the queue
            Ctrl+Alt+Up / Down    Global volume when enabled
            F7 / F8 / F9    Previous, play or pause, next
            F10 / F11 / F12    Player mute, volume down, volume up

            Numeric keypad
            4 / 5 / 6    Previous, play, next       8 / 2    Volume
            1 / 3    Skip ten tracks       7 / 9    Seek five seconds
            0    Open files       Ctrl+0    Open URL       Dot    Find track
            """
        ),
        (
            "Windows",
            """
            Alt+W    Main player       Alt+M    Minimize
            Alt+E    Playlist       Alt+L    Library       Alt+V    Video
            Ctrl+Tab    Next window       Ctrl+Shift+Tab    Previous
            Ctrl+W    Collapse or expand player or active playlist
            Ctrl+D    Toggle double size       Ctrl+E    EasyMove
            Ctrl+A    Always on top in the player
            Ctrl+Alt+A    Always on top in the playlist
            Alt+F    Main menu       Ctrl+P    Options
            Alt+S    Color themes       Alt+G    Equalizer
            Alt+K or Ctrl+K    Visualization settings
            Ctrl+Shift+K    Show or hide the visualization window
            Alt+Return    Fullscreen video or visuals, Escape to leave
            Ctrl+Alt+N    Start a separate temporary player
            F1    Keyboard help       Ctrl+F1    About
            Ctrl+F4    Close window       Command+Q    Quit
            """
        ),
        (
            "Playlist",
            """
            L    Add files       Shift+L or Insert    Add a folder
            Ctrl+L or Ctrl+Pad 0    Add a URL
            Ctrl+N    Clear       Ctrl+O    Open       Ctrl+S    Save
            Alt+3    Track info       Ctrl+E    Change entry locations
            Alt+I    Bookmark current track
            Up / Down    Move selection       Shift    Extend selection
            Home / End or Ctrl+Z / Ctrl+B    First or last row
            Page Up / Down    Move by one fifth of the visible rows
            Return    Play       Alt+Up / Down    Move selected rows
            Ctrl+A    Select all       Ctrl+I    Invert selection
            Delete    Remove       Ctrl+Delete    Keep only selection
            Alt+Delete    Drop missing local files from the list
            Ctrl+Shift+Delete    Clear all entries
            Ctrl+Shift+1 / 2 / 3    Sort by title, filename or path
            Ctrl+R    Reverse       Ctrl+Shift+R    Randomize
            Ctrl+Alt+G    Save as a web page
            """
        ),
        (
            "Equalizer",
            """
            Press Alt+G or click the EQ panel to focus it.
            Click the player above the drawer to return to playback keys.

            1 2 3 4 5 6 7 8 9 0    Raise bands 1 through 10
            Q W E R T Y U I O P    Lower bands 1 through 10
            Grave accent / Tab    Raise or lower the preamp
            N    Switch the EQ on or off
            A    Remember gain settings for each local file
            S    Preset menu       Ctrl+Alt+S    Load a preset

            The EQ processes local audio and compatible radio streams.
            EQ works on streams that supply audio samples.
            """
        ),
    ]
    static let common = [
        "F1": "help", "Ctrl+F1": "about", "Ctrl+F4": "close", "Ctrl+W": "shade", "Ctrl+D": "doubleSize",
        "Ctrl+T": "time", "Alt+W": "main", "Alt+E": "pl", "Alt+G": "equalizer", "Alt+V": "video",
        "Alt+L": "ml",
        "Ctrl+Tab": "cycle", "Ctrl+Shift+Tab": "cycleBack", "Alt+S": "themes", "Ctrl+P": "preferences",
        "Alt+F": "system", "Alt+K": "visualSettings", "Ctrl+K": "visualSettings",
        "Ctrl+Shift+K": "toggleScope",
        "Ctrl+J": "jumpTime", "J": "jump", "Pad .": "jump", "Ctrl+Alt+N": "newInstance",
        "Ctrl+Alt+B": "bookmarkCurrent", "Alt+M": "minimize", "Ctrl+H": "history", "Alt+3": "info",
        "R": "repeat", "S": "shuffle", "Z": "previous", "X": "play", "C": "pause", "V": "stop",
        "Shift+V": "fade",
        "Ctrl+V": "after", "B": "next", "L": "open", "Ctrl+L": "url", "Shift+L": "folder",
        "Left": "back", "Right": "forward", "Up": "volumeUp", "Down": "volumeDown",
        "Pad 1": "minusTen", "Pad 3": "plusTen", "Pad 4": "previous", "Pad 5": "play", "Pad 6": "next",
        "Pad 7": "back", "Pad 9": "forward", "Pad 8": "volumeUp", "Pad 2": "volumeDown",
        "Pad 0": "open", "Ctrl+Pad 0": "url", "Insert": "folder",
        "Ctrl+A": "top", "Ctrl+E": "easyMove", "Ctrl+Z": "first", "Ctrl+B": "last",
        "Alt+I": "menu:View", "Alt+O": "menu:Options", "Alt+P": "menu:Play", "Alt+H": "menu:Help",
        "Ctrl+O": "load", "Ctrl+S": "save", "Ctrl+F": "search", "Ctrl+0": "url", "Shift+Z": "back",
        "Shift+B": "forward",
        "Alt+Return": "fullscreen", "M": "mute", "T": "time", "Space": "space", "Return": "play",
    ]
    static let table = [
        "Ctrl+A": "selectAll", "Return": "playSelection", "Delete": "delete", "Up": "rowUp",
        "Down": "rowDown",
        "Home": "start", "End": "end", "Page Up": "pageUp", "Page Down": "pageDown",
        "Shift+Up": "extendUp", "Shift+Down": "extendDown",
    ]
    static let playlist = [
        "Ctrl+Alt+A": "top", "Ctrl+W": "playlistShade", "Ctrl+Z": "start", "Ctrl+B": "end",
        "Alt+I": "bookmarkCurrent", "L": "addFiles", "Ctrl+L": "addURL", "Shift+L": "addFolder",
        "Ctrl+N": "clear", "Ctrl+O": "load", "Ctrl+S": "save", "Ctrl+E": "editLocation",
        "Pad 0": "addFiles", "Ctrl+Pad 0": "addURL", "Insert": "addFolder", "Ctrl+I": "invert",
        "Ctrl+Delete": "crop", "Ctrl+Shift+Delete": "clear", "Alt+Down": "moveDown", "Alt+Up": "moveUp",
        "Alt+Delete": "missing", "Ctrl+Alt+G": "saveWeb", "Ctrl+Shift+1": "sortTitle", "Ctrl+Shift+2": "sortFile",
        "Ctrl+Shift+3": "sortPath", "Ctrl+R": "reverse", "Ctrl+Shift+R": "random", "Alt+P": "menu:Playlist",
    ]
    static let eq = [
        "N": "eq", "A": "autoEQ", "S": "presets", "Ctrl+Alt+S": "loadPreset",
        "`": "gainUp0", "Tab": "gainDown0",
    ]
    static let special: [UInt16: String] = [
        122: "F1", 118: "F4", 48: "Tab", 49: "Space", 36: "Return", 76: "Return", 51: "Delete", 117: "Delete",
        114: "Insert", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down", 123: "Left", 124: "Right",
        125: "Down", 126: "Up",
        65: "Pad .", 82: "Pad 0", 83: "Pad 1", 84: "Pad 2", 85: "Pad 3", 86: "Pad 4", 87: "Pad 5",
        88: "Pad 6",
        89: "Pad 7", 91: "Pad 8", 92: "Pad 9",
    ]
    static func chord(_ event: NSEvent) -> String {
        var key = special[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? ""
        let f = event.modifierFlags
        if f.contains(.shift), let digit = [18: "1", 19: "2", 20: "3"][Int(event.keyCode)] { key = digit }
        return (f.contains(.control) ? "Ctrl+" : "") + (f.contains(.option) ? "Alt+" : "")
            + (f.contains(.shift) ? "Shift+" : "") + key
    }
    static func command(_ chord: String, table view: LibraryView?, equalizer: Bool) -> String? {
        if let view {
            if view.isQueue, let id = playlist[chord] { return id }
            if let id = table[chord] { return id }
        } else if equalizer {
            if let id = eq[chord] { return id }
            if chord.count == 1, let c = chord.first {
                if let i = Array("1234567890").firstIndex(of: c) { return "gainUp\(i+1)" }
                if let i = Array("QWERTYUIOP").firstIndex(of: c) { return "gainDown\(i+1)" }
            }
        }
        return common[chord]
    }
}

extension App {
    func key(_ event: NSEvent) -> Bool {
        let table = event.window?.contentView as? LibraryView
        if table === library && library.showingResults && [36, 76].contains(event.keyCode) {
            library.activateMusic(enqueue: event.modifierFlags.contains(.shift))
            return true
        }
        let flags = event.modifierFlags
        if event.window === main, player.showingThemes,
            flags.intersection([.control, .option, .command]).isEmpty, player.themes.key(event.keyCode)
        {
            player.needsDisplay = true
            return true
        }
        if flags.contains(.command) {
            guard flags.intersection([.control, .option]).isEmpty else { return false }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "v":
                guard let raw = NSPasteboard.general.string(forType: .string), let track = Track.link(raw)
                else { return false }
                add([track], replace: !flags.contains(.shift))
            case "a" where table != nil: action("selectAll", from: table)
            default: return false
            }
            return true
        }
        let eq =
            event.window === main && player.eqFocused && !player.shaded
            && (player.skinPlan != nil || (prefs.showEQ && player.configTab == 0))
        if let list = table?.savedPlaylist, let i = table?.selected.first, table?.canReorder == true,
            table?.selected.count == 1, ["Alt+Up", "Alt+Down"].contains(Shortcuts.chord(event))
        {
            let to = i + (Shortcuts.chord(event) == "Alt+Up" ? -1 : 1)
            if catalog.store.playlists[list].tracks.indices.contains(to) {
                table?.reorderSaved(i, to)
                table?.reveal(to)
            }
            return true
        }
        guard let id = Shortcuts.command(Shortcuts.chord(event), table: table, equalizer: eq) else {
            return false
        }
        if event.isARepeat && !id.hasPrefix("gain")
            && ![
                "volumeUp", "volumeDown", "forward", "back", "rowUp", "rowDown", "moveDown", "moveUp",
                "pageUp", "pageDown", "extendUp", "extendDown",
            ].contains(id)
        {
            return true
        }
        if id.hasPrefix("gain"), let band = Int(id.drop(while: { !$0.isNumber })) {
            let delta = id.hasPrefix("gainUp") ? 1.0 : -1.0
            prefs.gains[band] = min(12, max(-12, prefs.gains[band] + delta))
            updateEQ(saveGains: true)
            reportEQ((hint("band\(band)") ?? "EQ") + String(format: "  %+.1f dB", prefs.gains[band]))
            return true
        }
        switch id {
        case "volumeDown", "volumeUp": changeVolume(prefs.volume + (id == "volumeUp" ? 5 : -5))
        case "space": if status == .stopped { play() } else { pause() }
        case "fade": fadeStop()
        case "first", "last":
            prepareTransport()
            playAt(id == "first" ? 0 : prefs.queue.tracks.count - 1)
        case "minusTen", "plusTen":
            prepareTransport()
            playAt(
                min(max(0, prefs.queue.index + (id == "minusTen" ? -10 : 10)), prefs.queue.tracks.count - 1))
        case "doubleSize": action(prefs.scale == Settings.scales.last ? "scale0" : "scale3")
        case "history":
            action("bookmarks")
            library.choose("Recently Played")
        case "main":
            if main.isVisible {
                if windows.contains(where: { $0 !== main && $0.isVisible }) {
                    unlinkWindows()
                    main.orderOut(nil)
                    windows.first(where: { $0.isVisible })?.makeKey()
                } else {
                    main.miniaturize(nil)
                }
            } else {
                showMain()
            }
        case "cycle", "cycleBack":
            let visible = windows.filter(\.isVisible)
            if let i = visible.firstIndex(where: { $0 === event.window }) {
                visible[(i + visible.count + (id == "cycle" ? 1 : -1)) % visible.count].makeKeyAndOrderFront(
                    nil)
            }
        case "newInstance":
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            config.arguments = ["--secondary"]
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
                if let error {
                    DispatchQueue.main.async {
                        PlayerDialog("Open Winamp", text: error.localizedDescription).showError()
                    }
                }
            }
        case "easyMove":
            easyMove.toggle()
            flash(easyMove ? "EasyMove on" : "EasyMove off")
        case "preferences", "themes", "equalizer":
            if player.skinPlan != nil {
                showMain()
                if id == "equalizer" {
                    player.eqFocused.toggle()
                } else {
                    let menu = id == "themes" ? "Skins" : "Options"
                    popup.open(menu, in: player, at: P(x: player.w / 2, y: 24))
                    popup.lists.last?.step(1)
                }
                break
            }
            showMain()
            let tab = id == "preferences" ? 1 : id == "themes" ? 2 : 0
            let close = tab == 0 && player.configTab == 0 && prefs.showEQ && !player.shaded
            player.configTab = tab
            player.eqFocused = tab == 0 && !close
            player.shaded = false
            prefs.showEQ = !close
            resizeMain()
        case "presets", "loadPreset":
            popup.open(
                id == "presets" ? "Presets" : "Load Preset", in: player, at: P(x: player.eqLeft + 7, y: 289))
            popup.lists.last?.step(1)
        case "system", "visualSettings":
            let surface = event.window?.contentView as? Surface ?? player
            popup.open(id == "system" ? "System" : "Visualization", in: surface, at: P(x: 6, y: 21.5))
            popup.lists.last?.step(1)
        case "toggleScope":
            if video.contentView is VideoView {
                flash("Video window in use")
            } else if video.isVisible {
                hideVideo()
            } else {
                if prefs.visual == 2 { prefs.visual = 0 }
                showVideo()
            }
        case "rowUp", "rowDown", "start", "end", "extendUp", "extendDown", "pageUp", "pageDown":
            table?.moveCursor(id)
        case "moveUp", "moveDown": moveSelected(id == "moveUp" ? -1 : 1)
        case "playlistShade": playlist.toggleShade()
        case "editLocation": editPlaylistLocations()
        case "missing": removeMissing()
        default:
            if id.hasPrefix("menu:") {
                let surface: Surface = table ?? player
                let heading = surface === library && id == "menu:View" ? "menu:Library.View" : id
                surface.displayIfNeeded()
                if surface.hits.contains(where: { $0.0 == heading }) {
                    surface.showHeading(heading)
                } else {
                    popup.open(String(id.dropFirst(5)), in: surface, at: P(x: 6, y: 21.5))
                }
                popup.lists.last?.step(1)
            } else {
                action(id, from: table)
            }
        }
        return true
    }
    private func showMain() {
        if main.isMiniaturized { main.deminiaturize(nil) }
        main.makeKeyAndOrderFront(nil)
    }
}

extension LibraryView {
    func moveCursor(_ id: String) {
        guard !rows.isEmpty else { return }
        let down = id.hasSuffix("Down")
        let extending = id.hasPrefix("extend")
        let step = id.hasPrefix("page") ? max(1, visibleCount / 5) : 1
        let delta = down ? step : -step
        var cursor = down ? selected.last : selected.first
        if extending && selected.first != selected.last {
            cursor = selected.first == anchor ? selected.last : selected.first
        }
        let target =
            id == "start"
            ? 0 : id == "end" ? rows.count - 1 : min(rows.count - 1, max(0, (cursor ?? -step) + delta))
        let start = selected.contains(anchor) ? anchor : target
        reveal(target)
        if extending {
            anchor = start
            selected = IndexSet(integersIn: min(start, target)...max(start, target))
        }
    }
    func toggleShade() {
        guard isQueue, let window = window as? AmpWindow else { return }
        let height = expandedHeight ?? 30
        expandedHeight = expandedHeight == nil ? window.logicalSize.height : nil
        window.resize(NSSize(width: window.logicalSize.width, height: height))
        if expandedHeight == nil { rebuild() }
        needsDisplay = true
    }
    func paintPlaylistShade() {
        let art = SkinTheme.current.paint("windowshade", "playlist", in: content, colors: [.body])
        if art == .none {
            let frame = rounded(content.insetBy(dx: 0.5, dy: 0.5), corner(8.15))
            frame.metal([0xf7f9ff, 0xdce0e9, 0x969fb1, 0x5a6374, 0x788396])
            Hardware.casing.draw(content, radius: corner(9.1))
            frame.edge(NSColor(0x121725), 1)
        }
        hit("drag", content)
        windowKey("system", R(6, 7, 14.5, 14.5))
        let lcd = R(26.5, 3.5, w - 72, 21.5)
        if SkinTheme.current.paint("miniDisplay", "windowshade", in: lcd, colors: [.display, .shadeInk]) == .none {
            rounded(lcd, 5).metal(
                [0x091631, 0x2e518a, 0x101f4b], SkinTheme.current.isInstalled ? .display : .body)
        }
        let text = app.current.map { "\(app.prefs.queue.index+1). " + $0.title } ?? "PLAYLIST EDITOR"
        NSBezierPath(rect: lcd.insetBy(dx: 5, dy: 0)).clipped {
            let ink = SkinTheme.current.isInstalled ? NSColor(0xffffff, .shadeInk) : .white
            ornament("title", in: lcd.insetBy(dx: 5, dy: 0), colors: [.shadeInk], state: ["text": text]) {
                TickerLine(text, shaded: true, role: .title).draw(x: 31, midY: lcd.midY, ink: ink)
            }
        }
        windowKey("shade", R(w - 37, 7, 14.5, 14.5))
        windowKey("pl", R(w - 21.5, 7, 14.5, 14.5))
    }
}

extension App {
    // Move in queue order so contiguous and disjoint selections retain their order.
    func moveSelected(_ delta: Int) {
        var selection = playlist.selected
        guard !selection.isEmpty else { return }
        var current = prefs.queue.index
        let indexes = delta > 0 ? Array(selection.reversed()) : Array(selection)
        for i in indexes {
            let target = i + delta
            guard prefs.queue.tracks.indices.contains(target), !selection.contains(target) else { continue }
            prefs.queue.tracks.swapAt(i, target)
            if current == i { current = target } else if current == target { current = i }
            if playlist.anchor == i { playlist.anchor = target }
            selection.remove(i)
            selection.insert(target)
        }
        prefs.queue.select(current)
        let edge = delta > 0 ? selection.last! : selection.first!
        let anchor = playlist.anchor
        playlist.reveal(edge)
        playlist.selected = selection
        playlist.anchor = anchor
        refresh()
    }
    func removeMissing() {
        let missing = IndexSet(
            prefs.queue.tracks.indices.filter {
                let url = prefs.queue.tracks[$0].url
                return url.isFileURL && !FileManager.default.fileExists(atPath: url.path)
            })
        if !missing.isEmpty { removeQueue(missing) }
        flash("Removed \(missing.count) missing files")
    }
    func editPlaylistLocations() {
        for i in playlist.selected where prefs.queue.tracks.indices.contains(i) {
            let old = prefs.queue.tracks[i]
            guard
                let value = prompt("Edit Playlist Entry", placeholder: "Filename or URL", value: old.location)
            else { break }
            guard value != old.location else { continue }
            let path = (value as NSString).expandingTildeInPath
            let part = old.url.fragment.flatMap { path.hasSuffix("#" + $0) ? $0 : nil }
            let file = URL(fileURLWithPath: part.map { String(path.dropLast($0.count + 1)) } ?? path)
            guard let url = path.hasPrefix("/") ? part.flatMap(file.part) ?? file : Track.link(value)?.url else {
                flash("Invalid location")
                break
            }
            if i == prefs.queue.index { stop() }
            prefs.queue.tracks[i] = Track(url)
        }
        refresh()
    }
}
