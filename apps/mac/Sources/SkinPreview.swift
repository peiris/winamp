import AVFoundation
import AppKit

// Winamp --skin-preview <skin folder> <output.png> lets an agent see its work.
enum SkinPreview {
    static let flag = "--skin-preview"
    static let isRequested = CommandLine.arguments.contains(flag)

    static func run() -> Int32 {
        let arguments = CommandLine.arguments
        guard let start = arguments.firstIndex(of: flag), arguments.count == start + 3 || arguments.count == start + 4 else {
            print("Usage: Winamp \(flag) <skin folder> <output.png> [place in the song, 0 to 1]")
            return 2
        }
        do {
            var source = URL(fileURLWithPath: arguments[start + 1])
            if SkinLibrary.packageTypes.contains(source.pathExtension.lowercased()) {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
                    "winamp-preview-\(getpid())", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                defer { source = folder }
                if let note = try SkinLibrary.unpack(source, to: folder).note { print("Note: " + note) }
            }
            defer {
                if source.path.contains("winamp-preview-") {
                    try? FileManager.default.removeItem(at: source)
                }
            }
            let loaded = try SkinLibrary.load(source)
            let theme = loaded.theme
            for warning in loaded.warnings { print("Warning: " + warning) }
            let pictures = Set(loaded.files).filter { $0.lowercased().hasSuffix(".png") }.compactMap {
                try? source.appendingPathComponent($0).resourceValues(forKeys: [.fileSizeKey]).fileSize
            }.reduce(0, +)
            if pictures > 2_000_000 {
                print("Warning: The PNG pictures take \(pictures / 1_000_000) MB. Save them as WebP, see Artwork in the guide")
            }
            SkinTheme.current = theme
            sample()
            if arguments.count == start + 4, let place = Double(arguments[start + 3]) {
                app.elapsed = app.duration * min(1, max(0, place))
            }
            if theme.showsLyrics { app.lyrics.rehearse() }
            app.script = SkinScript(theme)
            let output = URL(fileURLWithPath: arguments[start + 2])
            for visual in theme.visualizers { _ = try SkinShader.compile(visual).get() }
            isReading = true
            let sheets = try render()
            isReading = false
            func write(_ data: Data, _ suffix: String) throws {
                let name = output.deletingPathExtension().lastPathComponent + suffix + ".png"
                let place = suffix.isEmpty ? output : output.deletingLastPathComponent().appendingPathComponent(name)
                try data.write(to: place, options: .atomic)
                print("Wrote " + place.path)
            }
            try write(sheets.all, "")
            try write(sheets.player, "-player")
            if let sheet = try partSheet() { try write(sheet, "-parts") }
            print("Standard look: " + (missed.isEmpty ? "nothing" : missed.sorted().joined(separator: ", ")))
            let problems = problems(theme)
            for problem in problems { print("Problem: " + problem) }
            return problems.isEmpty ? 0 : 1
        } catch {
            print("Error: " + error.localizedDescription)
            return 1
        }
    }

    private struct Seen {
        let family: String
        let id: String?
        var size: NSSize
        var state: SkinTheme.State
    }
    private static var seen = [String: Seen]()
    private static var missed = Set<String>()
    private static var isDrawingSheet = false
    static func note(
        _ family: String, _ id: String?, _ size: NSSize, _ state: @autoclosure () -> SkinTheme.State
    ) {
        guard isRequested, !isDrawingSheet else { return }
        let key = id.map { family + "." + SkinArt.alias($0) } ?? family
        if let old = seen[key], old.size.width * old.size.height >= size.width * size.height { return }
        seen[key] = Seen(family: family, id: id, size: size, state: state())
    }
    // Compares each piece of text with the pixels it is about to cover, wherever they came from.
    private struct Word {
        let text: String
        let ink: String
        let contrast: CGFloat
        let place: String
        let center: P
    }
    private static var words: [Word] = []
    private static var isReading = false
    // Text on a layer of its own has other coordinates and can't be compared with what is under the layer.
    static var isLayered = false
    static func read(_ text: String, _ rect: R, _ ink: NSColor) {
        // Faded ink marks what can't be used right now.
        guard isRequested, isReading, !isLayered, !text.isEmpty, ink.alphaComponent > 0.6, let cg = NSGraphicsContext.current?.cgContext, let data = cg.data
        else { return }
        let area = rect.applying(cg.deviceMatrix).intersection(R(0, 0, CGFloat(cg.width), CGFloat(cg.height)))
        // A row that is half scrolled out of a list can't be read in any skin.
        let shown = rect.intersection(cg.boundingBoxOfClipPath)
        guard area.width >= 2, area.height >= 2, shown.height >= rect.height * 0.9 else { return }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var levels = [CGFloat]()
        for row in 0..<6 {
            for column in 0..<24 {
                let x = min(cg.width - 1, Int(area.minX + area.width * (CGFloat(column) + 0.5) / 24))
                let y = min(cg.height - 1, Int(area.minY + area.height * (CGFloat(row) + 0.5) / 6))
                let p = bytes + y * cg.bytesPerRow + x * 4
                let behind = NSColor(
                    srgbRed: CGFloat(p[0]) / 255, green: CGFloat(p[1]) / 255, blue: CGFloat(p[2]) / 255, alpha: 1)
                let front = ink.usingColorSpace(.sRGB) ?? ink
                let seen = behind.blended(withFraction: front.alphaComponent, of: front.withAlphaComponent(1)) ?? front
                levels.append(seen.contrast(behind))
            }
        }
        levels.sort()
        let view = Surface.painting
        let window = view.map { $0.skinWindow?.rawValue ?? "dialog" } ?? "menu"
        let word = Word(
            text: text, ink: ink.hex, contrast: levels[levels.count / 5], place: window, center: P(x: area.midX, y: area.midY))
        // Text with a shadow is drawn twice in nearly the same place, and the last one is what people read.
        if let last = words.last, last.text == text, hypot(last.center.x - area.midX, last.center.y - area.midY) < 6 {
            words.removeLast()
        }
        words.append(word)
    }
    private static func problems(_ theme: SkinTheme) -> [String] {
        var groups = [String: [Word]]()
        for word in words where word.contrast < 1.95 { groups[word.place + word.ink, default: []].append(word) }
        var found = groups.values.map { group -> (contrast: CGFloat, text: String) in
            var names = [String]()
            for word in group where !names.contains(word.text) { names.append(word.text) }
            let worst = group.map(\.contrast).min()!
            let examples = names.prefix(3).map { "\"\($0)\"" }.joined(separator: ", ")
            let rest = names.count > 3 ? " and \(names.count - 3) more" : ""
            return (
                worst,
                "Text in \(group[0].ink) is hard to read in the \(group[0].place) window: \(examples)\(rest). "
                    + String(format: "Its contrast is %.1f, and it needs 3", worst)
            )
        }.sorted { $0 < $1 }.map(\.text)
        if let layout = theme.layouts[.player] {
            let parts = Set(layout.parts.map(\.name))
            for (name, use, actions) in [("transport.play", "play", ["play", "playPause"]), ("windowKey.close", "close the player", ["close", "quit"])]
            where !parts.contains(name) && !(name == "transport.play" && parts.contains("transport.playPause")) && !layout.parts.contains(where: { actions.contains($0.action ?? "") }) {
                found.append("The main window has no way to \(use). Add \(name) to its layout")
            }
            for name in ["panelKey.shuffle", "panelKey.repeat", "key.mute", "key.eq"]
            where parts.contains(name) && theme.art[name] != nil && theme.art[name + ":on"] == nil {
                found.append("\(name) looks the same on and off. Add \(name):on")
            }
        }
        return found
    }
    static func miss(_ name: String) { if isRequested && !isDrawingSheet { missed.insert(name) } }

    private static func partSheet() throws -> Data? {
        let theme = SkinTheme.current
        isDrawingSheet = true
        defer { isDrawingSheet = false }
        let parts = seen.filter { key, part in
            part.size.width <= 460 && part.size.height <= 160
                && (theme.isScripted(part.family, part.id) || theme.hasArt(for: key) || theme.hasArt(for: part.family))
        }.sorted { $0.key < $1.key }
        guard !parts.isEmpty else { return nil }
        let states = ["normal"] + SkinArt.states.dropLast()
        let cell = NSSize(width: 118, height: 44)
        let wide = 130 + cell.width * CGFloat(states.count)
        let columns = max(1, Int((Double(parts.count) / 32).rounded(.up)))
        let rows = (parts.count + columns - 1) / columns
        return try picture(NSSize(width: wide * CGFloat(columns), height: CGFloat(rows) * cell.height + 22)) {
            for (i, (name, part)) in parts.enumerated() {
                let left = CGFloat(i / rows) * wide
                let top = 22 + CGFloat(i % rows) * cell.height
                if i % rows == 0 {
                    for (n, state) in states.enumerated() {
                        write(state, R(left + 130 + CGFloat(n) * cell.width, 4, cell.width, 14))
                    }
                }
                write(name, R(left + 6, top + cell.height / 2 - 7, 122, 14))
                for (n, state) in states.enumerated() {
                    guard let cg = NSGraphicsContext.current?.cgContext else { return }
                    let scale = min(1, (cell.width - 10) / part.size.width, (cell.height - 6) / part.size.height)
                    cg.saveGState()
                    cg.translateBy(
                        x: left + 130 + CGFloat(n) * cell.width, y: top + (cell.height - part.size.height * scale) / 2)
                    cg.scaleBy(x: scale, y: scale)
                    theme.paint(
                        part.family, part.id, in: R(origin: .zero, size: part.size), down: state == "pressed",
                        on: state == "on", hot: state == "hover", off: state == "disabled",
                        selected: state == "selected", playing: state == "playing",
                        ink: part.family == "row" ? .rowInk(selected: state == "selected") : .keyInk,
                        track: app.current, state: part.state)
                    cg.restoreGState()
                }
            }
        }
    }
    private static func write(_ text: String, _ r: R) {
        let font = NSFont.systemFont(ofSize: 10)
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white]).draw(in: r)
    }
    private static func picture(_ size: NSSize, _ body: () throws -> Void) throws -> Data {
        // Stay inside the size that image readers accept.
        let scale = min(2, 7900 / max(size.width, size.height))
        guard
            let context = CGContext(
                data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw SkinError("Couldn’t create the preview") }
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        try body()
        context.setBlendMode(.destinationOver)
        context.setFillColor(CGColor(gray: 0.45, alpha: 1))
        context.fill(R(origin: .zero, size: size))
        guard let image = context.makeImage(),
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw SkinError("Couldn’t create the preview") }
        return data
    }

    private static func cover(_ i: Int) -> NSImage {
        NSImage(size: NSSize(width: 240, height: 240), flipped: false) { r in
            let hue = CGFloat(i) * 0.17
            NSGradient(
                starting: NSColor(hue: hue.truncatingRemainder(dividingBy: 1), saturation: 0.7, brightness: 0.85, alpha: 1),
                ending: NSColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 0.3, alpha: 1))?
                .draw(in: r, angle: -60)
            NSColor.white.withAlphaComponent(0.8).setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 62 + CGFloat(i * 6), dy: 62 + CGFloat(i * 6))).fill()
            return true
        }
    }

    private static func sample() {
        let songs = [
            ("DJ Mike Llama - Llama Whippin' Intro", 5), ("Northern Lights - Slow Orbit", 254),
            ("The Paper Boats - Harbour Street", 198), ("Kite Season - Long Way Down", 221),
            ("Marble Arcade - Night Bus", 243), ("Glasshouse - Every Other Sunday", 187),
        ]
        app.prefs.queue.tracks = songs.enumerated().map { i, song in
            var track = Track(URL(fileURLWithPath: "/Music/\(i).mp3"), title: song.0)
            track.duration = Double(song.1)
            return track
        }
        app.prefs.queue.select(1)
        app.prefs.queue.shuffle = true
        app.prefs.scrollTitle = false
        app.prefs.milkdrop = false
        app.prefs.showEQ = true
        app.prefs.eq = true
        app.prefs.gains = [0, 5, 4, 1, -2, -3, -1, 2, 4, 5, 5]
        app.prefs.recent = app.prefs.queue.tracks
        app.prefs.library = app.prefs.queue.tracks
        for (i, track) in app.prefs.queue.tracks.enumerated() where i != 4 {
            app.catalog.showArt(cover(i), for: track)
            app.catalog.store.songs[track.location, default: Song()].rating = i % 6
        }
        app.status = .playing
        app.elapsed = 78
        app.duration = 254

        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        buffer.frameLength = 4096
        let bands = [50.0, 90, 180, 350, 650, 1200, 2100, 3700, 6300, 11000, 16000]
        for i in 0..<4096 {
            buffer.floatChannelData![0][i] = bands.enumerated().reduce(Float.zero) { sum, band in
                let level = 0.16 / pow(1.5, Double(band.offset))
                return sum + Float(level * sin(2 * .pi * band.element * Double(i) / 44100))
            }
        }
        let window = SampleWindow()
        window.push(buffer.mutableAudioBufferList, frames: 4096, rate: 44100)
        app.spectrum.isDetailed = true
        app.spectrum.update(input: window)
    }

    private static func render() throws -> (all: Data, player: Data) {
        app.playlist.selected = IndexSet(integer: 3)
        app.playlist.hover = "row2"
        app.library.hover = "row3"
        app.library.choose("Recently Played")
        app.library.selected = IndexSet(integer: 2)
        app.script?.fire("start")
        app.library.styleSearchEditor()
        app.playlist.styleSearchEditor()
        let video = VideoView(frame: R(0, 0, 425, 312))
        let menu = NSMenu()
        for (title, id) in [
            ("Play", "play"), ("Shuffle", "shuffle"), ("", ""), ("Skins", "skins"), ("Exit", "quit"),
        ] {
            let item = title.isEmpty ? .separator() : NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.representedObject = id
            item.isEnabled = true
            if id == "shuffle" { item.state = .on }
            if id == "skins" { item.submenu = NSMenu() }
            menu.addItem(item)
        }
        let list = MenuList(menu: menu, limit: NSSize(width: 400, height: 400))
        list.select(1)
        let menus = [list] + ["Play", "Options"].map {
            MenuList(menu: app.menu($0), limit: NSSize(width: 400, height: 900))
        }
        func shaded(_ body: () -> NSSize) -> NSSize {
            app.player.shaded = true
            defer { app.player.shaded = false }
            return body()
        }
        func pressed(_ body: () -> NSSize) -> NSSize {
            let theme = SkinTheme.current
            app.player.pressed =
                theme.onePlayButton || theme.layouts[.player]?.names.contains("transport.playPause") == true
                ? "playPause" : "play"
            app.player.hover = "next"
            app.prefs.showEQ = false
            app.prefs.muted = true
            app.prefs.queue.loop = 2
            app.prefs.visual = 1
            app.status = .paused
            defer {
                app.player.pressed = ""
                app.player.hover = ""
                app.prefs.showEQ = true
                app.prefs.muted = false
                app.prefs.queue.loop = 0
                app.prefs.visual = 0
                app.status = .playing
            }
            return body()
        }
        func surface(_ view: Surface, _ standard: NSSize, at p: P?) -> NSSize {
            let edges = view.skinMargins
            let size = view.skinPlan?.base(open: view.drawerOpen) ?? standard
            let whole = NSSize(
                width: size.width + edges.left + edges.right, height: size.height + edges.top + edges.bottom)
            guard let p, let context = NSGraphicsContext.current?.cgContext else { return whole }
            view.margins = edges
            view.frame = R(origin: .zero, size: whole)
            view.bounds = R(-edges.left, -edges.top, whole.width, whole.height)
            view.layoutSubtreeIfNeeded()
            (view as? LibraryView)?.rebuild()
            context.saveGState()
            context.translateBy(x: p.x + edges.left, y: p.y + edges.top)
            context.clip(to: view.bounds)
            view.draw(view.bounds)
            context.restoreGState()
            return whole
        }
        // The words in native text fields are drawn by their own views.
        func fields(_ view: NSView, in root: Surface) {
            for child in view.subviews where !child.isHidden {
                if let field = child as? NSTextField {
                    field.cell?.draw(withFrame: field.convert(field.bounds, to: root), in: root)
                }
                fields(child, in: root)
            }
        }
        func dialog(_ view: DialogSurface, at p: P?) -> NSSize {
            let size = surface(view, view.frame.size, at: nil)
            guard let p, let context = NSGraphicsContext.current?.cgContext else { return size }
            let edges = view.skinMargins
            let inner = NSSize(
                width: size.width - edges.left - edges.right, height: size.height - edges.top - edges.bottom)
            _ = surface(view, inner, at: p)
            context.saveGState()
            context.translateBy(x: p.x + edges.left, y: p.y + edges.top)
            fields(view, in: view)
            context.restoreGState()
            return size
        }
        func section(_ name: String, _ body: () -> NSSize) -> NSSize {
            app.library.choose(name)
            app.library.selected = IndexSet(integer: 2)
            app.library.rebuild()
            return body()
        }
        func still(_ image: CGImage, at p: P?) -> NSSize {
            let size = NSSize(width: image.width / 2, height: image.height / 2)
            if let p {
                NSImage(cgImage: image, size: size).draw(
                    in: R(origin: p, size: size), from: .zero, operation: .sourceOver, fraction: 1,
                    respectFlipped: true, hints: nil)
            }
            return size
        }
        let stills = try SkinTheme.current.visualizers.map { try SkinShader.still($0, NSSize(width: 850, height: 500)) }
        let jump = JumpDialog()
        let rules = SmartListDialog(nil)
        let details = SongDialog([app.prefs.queue.tracks[1]])
        let message = PlayerDialog("Message", text: "Add songs, then press Play.", inputs: [("Name", "")], secondary: "Cancel")
        let files = FileDialog(.audio, directory: URL(fileURLWithPath: "/System/Library"))
        let card = app.notifier.card
        card.track = app.current
        // Each entry measures itself without a position and paints itself with one.
        var left: [(P?) -> NSSize] = [
            { surface(app.player, NSSize(width: 425, height: 336), at: $0) },
            { surface(app.playlist, NSSize(width: 425, height: 318), at: $0) },
            { p in pressed { surface(app.player, NSSize(width: 425, height: 197), at: p) } },
        ]
        if app.player.skinPlan == nil {
            for tab in 1...2 {
                left.append { p in
                    app.player.configTab = tab
                    defer { app.player.configTab = 0 }
                    return surface(app.player, NSSize(width: 425, height: 336), at: p)
                }
            }
        }
        left += [
            { surface(card, Notifier.Card.standard, at: $0) },
            { surface(app.scope, NSSize(width: 425, height: 250), at: $0) },
        ]
        let right: [(P?) -> NSSize] = [
            { p in section("Recently Played") { surface(app.library, NSSize(width: 958, height: 419), at: p) } },
            { p in shaded { surface(app.player, NSSize(width: 768, height: 30), at: p) } },
            { p in section("Audio") { surface(app.library, NSSize(width: 958, height: 480), at: p) } },
            { p in
                section("YouTube") {
                    app.library.suggestions.present(["northern lights", "northern lights live"], in: app.library)
                    defer { app.library.suggestions.dismiss(in: app.library) }
                    return surface(app.library, NSSize(width: 958, height: 342), at: p)
                }
            },
            { surface(video, NSSize(width: 614, height: 312), at: $0) },
            { p in
                var x: CGFloat = 0
                for menu in menus {
                    if let p, let context = NSGraphicsContext.current?.cgContext {
                        context.saveGState()
                        context.translateBy(x: p.x + x, y: p.y)
                        menu.draw(menu.bounds)
                        context.restoreGState()
                    }
                    x += menu.frame.width + 10
                }
                return NSSize(width: x - 10, height: menus.map(\.frame.height).max()!)
            },
        ]
        let third: [(P?) -> NSSize] =
            [jump, details, rules, message, files].map { view in { dialog(view, at: $0) } }
            + stills.map { image in { still(image, at: $0) } }
        let gap: CGFloat = 10
        func sheet(_ columns: [[(P?) -> NSSize]]) throws -> Data {
            let sizes = columns.map { $0.map { $0(nil) } }
            let widths = sizes.map { $0.map(\.width).max()! }
            let canvas = NSSize(
                width: widths.reduce(gap) { $0 + $1 + gap },
                height: sizes.map { $0.reduce(gap) { $0 + $1.height + gap } }.max()!)
            return try picture(canvas) {
                var x = gap
                for (i, column) in columns.enumerated() {
                    var y = gap
                    for (paint, size) in zip(column, sizes[i]) {
                        _ = paint(P(x: x, y: y))
                        y += size.height + gap
                    }
                    x += widths[i] + gap
                }
            }
        }
        return (try sheet([left, right, third]), try sheet([[left[0], left[1]], [left[2]]]))
    }
}
