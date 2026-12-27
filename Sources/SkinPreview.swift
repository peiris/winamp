import AVFoundation
import AppKit

// winamp-mac --skin-preview <skin folder> <output.png> lets an agent see its work.
enum SkinPreview {
    static let flag = "--skin-preview"
    static var isRequested: Bool { CommandLine.arguments.contains(flag) }

    static func run() -> Int32 {
        let arguments = CommandLine.arguments
        guard let start = arguments.firstIndex(of: flag), arguments.count == start + 3 else {
            print("Usage: winamp-mac \(flag) <skin folder> <output.png>")
            return 2
        }
        do {
            var source = URL(fileURLWithPath: arguments[start + 1])
            if SkinLibrary.packageTypes.contains(source.pathExtension.lowercased()) {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
                    "winamp-mac-preview-\(getpid())", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                defer { source = folder }
                if let note = try SkinLibrary.unpack(source, to: folder).note { print("Note: " + note) }
            }
            defer {
                if source.path.contains("winamp-mac-preview-") {
                    try? FileManager.default.removeItem(at: source)
                }
            }
            let (theme, warnings) = try SkinLibrary.load(source)
            for warning in warnings { print("Warning: " + warning) }
            SkinTheme.current = theme
            sample()
            app.script = SkinScript(theme)
            let output = URL(fileURLWithPath: arguments[start + 2])
            try render().write(to: output, options: .atomic)
            print("Wrote " + output.path)
            return 0
        } catch {
            print("Error: " + error.localizedDescription)
            return 1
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
        app.prefs.showEQ = true
        app.prefs.eq = true
        app.prefs.gains = [0, 5, 4, 1, -2, -3, -1, 2, 4, 5, 5]
        app.prefs.recent = app.prefs.queue.tracks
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
        app.spectrum.update(input: window)
    }

    private static func render() throws -> Data {
        app.playlist.selected = IndexSet(integer: 3)
        app.library.choose("Recently Played")
        app.library.selected = IndexSet(integer: 2)
        app.script?.fire("start")
        let video = VideoView(frame: R(0, 0, 354, 260))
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
        func shaded(_ body: () -> NSSize) -> NSSize {
            app.player.shaded = true
            defer { app.player.shaded = false }
            return body()
        }
        func pressed(_ body: () -> NSSize) -> NSSize {
            app.player.pressed = "play"
            app.player.hover = "next"
            app.prefs.showEQ = false
            app.prefs.muted = true
            app.prefs.queue.loop = 1
            defer {
                app.player.pressed = ""
                app.player.hover = ""
                app.prefs.showEQ = true
                app.prefs.muted = false
                app.prefs.queue.loop = 0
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
        // Each entry measures itself without a position and paints itself with one.
        let left: [(P?) -> NSSize] = [
            { surface(app.player, NSSize(width: 354, height: 280), at: $0) },
            { surface(app.playlist, NSSize(width: 354, height: 265), at: $0) },
            { p in pressed { surface(app.player, NSSize(width: 354, height: 164), at: p) } },
        ]
        let right: [(P?) -> NSSize] = [
            { surface(app.library, NSSize(width: 798, height: 349), at: $0) },
            { p in shaded { surface(app.player, NSSize(width: 640, height: 25), at: p) } },
            { surface(video, NSSize(width: 354, height: 260), at: $0) },
            { p in
                if let p, let context = NSGraphicsContext.current?.cgContext {
                    context.saveGState()
                    context.translateBy(x: p.x, y: p.y)
                    list.draw(list.bounds)
                    context.restoreGState()
                }
                return list.frame.size
            },
        ]
        let gap: CGFloat = 10
        let sizes = [left, right].map { $0.map { $0(nil) } }
        let widths = sizes.map { $0.map(\.width).max()! }
        let canvas = NSSize(
            width: widths[0] + widths[1] + 3 * gap,
            height: sizes.map { $0.reduce(gap) { $0 + $1.height + gap } }.max()!)
        let scale: CGFloat = 2
        guard
            let context = CGContext(
                data: nil, width: Int(canvas.width * scale), height: Int(canvas.height * scale),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw SkinError("Couldn’t create the preview") }
        context.translateBy(x: 0, y: canvas.height * scale)
        context.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        for (i, column) in [left, right].enumerated() {
            var y = gap
            for (paint, size) in zip(column, sizes[i]) {
                _ = paint(P(x: i == 0 ? gap : widths[0] + 2 * gap, y: y))
                y += size.height + gap
            }
        }
        context.setBlendMode(.destinationOver)
        context.setFillColor(CGColor(gray: 0.45, alpha: 1))
        context.fill(R(origin: .zero, size: canvas))
        guard let image = context.makeImage(),
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw SkinError("Couldn’t create the preview") }
        return data
    }
}
