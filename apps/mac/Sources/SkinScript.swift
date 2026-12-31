import AppKit
import JavaScriptCore

// A skin's script runs in a bare JavaScript engine. It has no files, network, windows or
// timers of its own. It sees what is playing, moves the skin's parts and draws canvases.
final class SkinScript {
    // Stop a script that never returns. JavaScriptCore has this call but no public header for it.
    private typealias Limit =
        @convention(c) (
            JSContextGroupRef, Double,
            (@convention(c) (JSContextRef?, UnsafeMutableRawPointer?) -> Bool)?, UnsafeMutableRawPointer?
        ) -> Void
    private static let limit: Limit? = dlsym(
        UnsafeMutableRawPointer(bitPattern: -2), "JSContextGroupSetExecutionTimeLimit"
    ).map { unsafeBitCast($0, to: Limit.self) }
    private static let actions: Set<String> = [
        "previous", "play", "pause", "stop", "playPause", "next", "back", "forward", "shuffle", "repeat", "mute",
        "playlist", "library", "video", "drawer", "shade", "eq", "autoEQ", "time", "visualization", "lyrics", "lyricsEarlier", "lyricsLater",
        "nextScene",
    ]

    let theme: SkinTheme
    private let context: JSContext
    private(set) var changes = [SkinWindow: [String: SkinChange]]()
    private(set) var version = 0
    private(set) var problem: String?
    private final class Drawing {
        let text: String
        let steps: [[Any]]
        let isLive: Bool
        let keepsContent: Bool
        let epoch: Int
        let isCostly: Bool
        // Its script can stay the same while the picture in it changes.
        let hasPictures: Bool
        var uses = 0
        init(_ text: String, _ steps: [[Any]], isLive: Bool, keepsContent: Bool, epoch: Int) {
            self.text = text
            self.steps = steps
            self.isLive = isLive
            self.keepsContent = keepsContent
            self.epoch = epoch
            let kinds = Set(steps.compactMap { $0.first as? String })
            hasPictures = kinds.contains("video") || kinds.contains("visualizer")
            isCostly = kinds.contains("shadow") && !kinds.contains("image") && !hasPictures
        }
    }
    // Quartz computes a shadow again each time it is drawn, which is far slower than showing a picture of it.
    private let stills: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 128 << 20
        return cache
    }()
    private var drawings = [String: Drawing]()
    private(set) var painters = Set<String>()
    private var epoch = 0
    private var updated = false
    private var failures = 0
    private var slowDrawings = 0
    private var last = Date.distantPast
    private var began = Date()
    private var running = true
    private var responding = false
    private var warned = Set<String>()

    init?(_ theme: SkinTheme) {
        guard let text = theme.script, let context = JSContext(), let limit = Self.limit else { return nil }
        self.theme = theme
        self.context = context
        limit(JSContextGetGroup(context.jsGlobalContextRef), 0.25, { _, _ in true }, nil)
        context.exceptionHandler = { [weak self] _, error in self?.failed(error) }
        let act: @convention(block) (String, JSValue) -> Void = { [weak self] name, value in
            self?.act(name, value)
        }
        context.setObject(act, forKeyedSubscript: "__act" as NSString)
        context.setObject(
            { app.prefs.queue.tracks.prefix(2000).map(\.title) } as @convention(block) () -> [String],
            forKeyedSubscript: "__tracks" as NSString)
        let measure: @convention(block) (String, Double, String) -> Double = { [weak self] text, size, name in
            guard let self, size.isFinite else { return 0 }
            let font = self.font(name, min(400, max(1, size)))
            return ceil((String(text.prefix(500)) as NSString).size(withAttributes: [.font: font]).width)
        }
        context.setObject(measure, forKeyedSubscript: "__measure" as NSString)
        let place: @convention(block) (String, String) -> [String: Double]? = { window, name in
            guard let window = SkinWindow(rawValue: window) else { return nil }
            let views = [app.player, app.playlist, app.library, app.video.contentView as? Surface]
            let view = views.compactMap { $0 }.first { $0.skinWindow == window }
            guard let part = view?.skinLayout?.part(name) ?? SkinTheme.current.layouts[window]?.part(name) else { return nil }
            let r = part.frame
            return [
                "x": r.minX, "y": r.minY, "width": r.width, "height": r.height, "opacity": part.change.opacity ?? 1,
                "turn": part.change.turn ?? 0, "scale": part.change.scale ?? 1,
            ].mapValues { Double($0) }
        }
        context.setObject(place, forKeyedSubscript: "__place" as NSString)
        context.setObject(
            {
                guard app.lyrics.showing else { return [] }
                return app.lyrics.lines.map { ["time": $0.start - app.lyrics.shift, "text": $0.text] }
            } as @convention(block) () -> [[String: Any]], forKeyedSubscript: "__lyrics" as NSString)
        context.evaluateScript(Self.prelude)
        update()
        context.evaluateScript(text, withSourceURL: URL(string: "skin.js"))
        for name in painters.sorted()
        where name != "*" && name != "text" && !name.hasPrefix("text.") && (name.contains(":") || !SkinArt.recognizes(name)) {
            report("draw(\"\(name)\") is not a known part")
        }
        fire("start")
    }

    private func failed(_ error: JSValue?) {
        let line = error?.objectForKeyedSubscript("line")?.toInt32() ?? 0
        report(error?.toString() ?? "stopped", line: Int(line))
    }
    private func report(_ text: String, line: Int = 0) {
        if problem == nil {
            let problem = "Script" + (line > 0 ? " line \(line)" : "") + ": " + text
            self.problem = problem
            if SkinPreview.isRequested {
                print("Warning: " + problem)
            } else {
                app.flash("Skin " + problem, seconds: 8)
            }
        }
        failures += 1
        if text.contains("terminated") || failures > 20 {
            running = false
            painters = []
        }
    }

    private func update() {
        let meter = app.spectrum
        let state: [String: Any] = [
            "status": ["playing", "paused", "stopped", "loading"].first {
                app.skinCondition($0, in: app.player)
            } ?? "stopped",
            "title": app.artistAndTitle.1, "artist": app.artistAndTitle.0, "song": app.nowPlaying ?? "",
            "position": app.elapsed, "duration": app.duration, "volume": app.prefs.volume,
            "balance": app.prefs.balance, "muted": app.prefs.muted, "appleMusic": app.appleMusic.isStreaming,
            "hasVideo": app.pictures.hasPictures, "lyric": app.lyrics.line(), "lyricsOffset": app.lyrics.shift,
            "lyricsEdition": app.lyrics.showing ? app.lyrics.edition : -1, "shuffle": app.prefs.queue.shuffle,
            "repeat": app.prefs.queue.loop, "eq": app.prefs.eq, "gains": app.prefs.gains,
            "index": app.prefs.queue.index, "count": app.prefs.queue.tracks.count,
            "levels": meter.levels, "peaks": meter.peaks, "wave": meter.wave,
            "bass": app.skinValue("bass"), "mid": app.skinValue("mid"), "treble": app.skinValue("treble"),
            "level": app.skinValue("level"),
        ]
        context.objectForKeyedSubscript("__state")?.call(withArguments: [state])
        updated = true
    }

    // Only a click or key press lets a script do what the matching button does.
    func listens(_ event: String, _ name: String) -> Bool {
        running && context.objectForKeyedSubscript("__listens")?.call(withArguments: [event, name])?.toBool() == true
    }
    func fire(_ event: String, _ name: String = "", _ values: [CGFloat] = []) {
        guard running else { return }
        if !values.isEmpty { update() }
        responding = event == "click"
        if context.objectForKeyedSubscript("__fire")?.call(withArguments: [event, name] + values.map { Double($0) })?.toBool() == true {
            epoch += 1
        }
        responding = false
    }

    func tick(_ views: [SkinHost]) {
        guard running, -last.timeIntervalSinceNow > 0.03 else { return }
        last = Date()
        update()
        if context.objectForKeyedSubscript("__tick")?.call(withArguments: [time])?.toBool() == true { epoch += 1 }
        guard running else {
            for view in views where !view.drawings.entries.isEmpty { view.needsDisplay = true }
            return
        }
        for view in views {
            for entry in view.drawings.entries {
                let key = Self.key(entry.name, entry.size, entry.state)
                guard let old = drawings[key], old.isLive || old.epoch != epoch else { continue }
                if render(entry.name, entry.size, entry.state, key)?.text != old.text || old.hasPictures {
                    view.setNeedsDisplay(entry.rect.insetBy(dx: -5, dy: -5))
                }
            }
        }
    }
    private var time: Double { SkinPreview.isRequested ? 1 : -began.timeIntervalSinceNow }
    private static func key(_ name: String, _ size: NSSize, _ state: String) -> String {
        "\(name)|\(size.width)|\(size.height)|\(state)"
    }
    @discardableResult
    private func render(_ name: String, _ size: NSSize, _ state: String, _ key: String) -> Drawing? {
        if !updated { update() }
        guard running,
            let text = context.objectForKeyedSubscript("__draw")?.call(
                withArguments: [name, size.width, size.height, time, state])?.toString(), text != "undefined"
        else { return nil }
        if let old = drawings[key], old.text == text, old.epoch == epoch { return old }
        guard let parts = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [Any], parts.count == 4
        else { return nil }
        if SkinPreview.isRequested, let step = parts[3] as? String, !warned.contains(name) {
            warned.insert(name)
            print("Warning: Script: draw(\"\(name)\") gave g.\(step) something that is not a number")
        }
        if drawings.count > 3000 { drawings = [:] }
        let drawing = Drawing(
            text, parts[2] as? [[Any]] ?? [], isLive: parts[0] as? Bool ?? false,
            keepsContent: parts[1] as? Bool ?? false, epoch: epoch)
        drawings[key] = drawing
        return drawing
    }

    private func act(_ name: String, _ value: JSValue) {
        switch name {
        case "do":
            let action = value.toString() ?? ""
            guard Self.actions.contains(action) || (responding && SkinLayout.actions[action] != nil) else {
                report("\"\(action)\" only works while answering a click")
                return
            }
            RunLoop.main.perform { app.skinAction(action, from: app.player) }
        case "seek": if app.duration > 0 { app.seek(min(app.duration, max(0, value.toDouble()))) }
        case "volume": app.changeVolume(Int(min(100, max(0, value.toDouble()))))
        case "balance": app.player.setBalance(value.toDouble())
        case "gain":
            let index = Int(value.atIndex(0).toInt32())
            if (0...10).contains(index) { app.player.setGain(index, value.atIndex(1).toDouble()) }
        case "track":
            let index = Int(value.toInt32())
            if app.prefs.queue.tracks.indices.contains(index) { app.playAt(index) }
        case "draw":
            let name = value.toString() ?? ""
            guard !name.hasPrefix("canvas.") else { return }
            painters.insert(name)
            theme.artist = self
        case "search":
            guard responding else {
                report("player.search only works while answering a click")
                return
            }
            let text = String((value.atIndex(0).toString() ?? "").prefix(200)), isApple = value.atIndex(1).toString() == "appleMusic"
            RunLoop.main.perform {
                guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
                    app.action(isApple ? "searchAppleMusic" : "search")
                    return
                }
                if !app.lib.isVisible { app.action("ml") }
                app.lib.makeKeyAndOrderFront(nil)
                if isApple { app.library.searchAppleMusic(text) } else { app.library.findMusic(text, enqueue: false) }
            }
        case "lyricsOffset": app.lyrics.move(to: value.toDouble())
        case "message": app.flash(String((value.toString() ?? "").prefix(200)))
        case "sound": app.playSound(value.toString() ?? "")
        case "log": print("Script: " + (value.toString() ?? ""))
        case "part":
            guard let window = SkinWindow(rawValue: value.atIndex(0).toString() ?? ""),
                let part = value.atIndex(1).toString(), let options = value.atIndex(2)
            else { return }
            var change = changes[window]?[part] ?? SkinChange()
            func number(_ key: String) -> CGFloat? {
                guard let item = options.objectForKeyedSubscript(key), item.isNumber else { return nil }
                let number = item.toDouble()
                return number.isFinite ? CGFloat(min(100_000, max(-100_000, number))) : nil
            }
            if let item = options.objectForKeyedSubscript("visible"), item.isBoolean {
                change.visible = item.toBool()
            }
            if let item = options.objectForKeyedSubscript("text"), !item.isUndefined {
                change.text = String((item.toString() ?? "").prefix(1000))
            }
            change.x = number("x") ?? change.x
            change.y = number("y") ?? change.y
            change.width = number("width").map { min(6000, max(1, $0)) } ?? change.width
            change.height = number("height").map { min(6000, max(1, $0)) } ?? change.height
            change.opacity = number("opacity").map { min(1, max(0, $0)) } ?? change.opacity
            change.turn = number("turn") ?? change.turn
            change.scale = number("scale").map { min(50, max(0, $0)) } ?? change.scale
            change.frame = number("frame").map { Int($0) } ?? change.frame
            guard changes[window]?[part] != change else { return }
            changes[window, default: [:]][part] = change
            version += 1
            for view in [app.player, app.playlist, app.library, app.video.contentView as? Surface]
            where view?.skinWindow == window { view?.needsDisplay = true }
        default: break
        }
    }

    @discardableResult
    func paint(_ name: String, in rect: R, state: [String: Any] = [:], track: Track? = nil) -> ArtMatch {
        let data =
            JSONSerialization.isValidJSONObject(state)
            ? try? JSONSerialization.data(withJSONObject: state, options: .sortedKeys) : nil
        let state = data.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let key = Self.key(name, rect.size, state)
        let kept = drawings[key].flatMap { $0.isLive || $0.epoch == epoch ? $0 : nil }
        guard let drawing = kept ?? render(name, rect.size, state, key) else { return .none }
        SkinDrawings.host?.drawings.add(name, rect, state)
        let match = drawing.keepsContent ? ArtMatch.family : .own
        guard let cg = NSGraphicsContext.current?.cgContext, cg.boundingBoxOfClipPath.intersects(rect) else {
            return match
        }
        let track = track ?? app.current
        let clip = name.hasPrefix("canvas.") ? rect : rect.insetBy(dx: -4, dy: -4)
        drawing.uses += 1
        if drawing.isCostly, !drawing.isLive || drawing.uses > 1, show(drawing, name, in: rect, clip: clip, cg, track) {
            return match
        }
        draw(drawing.steps, in: rect, clip: clip, cg, track)
        return match
    }

    private func show(
        _ drawing: Drawing, _ name: String, in rect: R, clip: R, _ cg: CGContext, _ track: Track?
    ) -> Bool {
        let matrix = cg.deviceMatrix
        guard matrix.b == 0, matrix.c == 0, matrix.a != 0, matrix.d != 0 else { return false }
        let (across, down) = (abs(matrix.a), abs(matrix.d))
        let area = cg.snapped(clip)
        let (width, height) = (Int((area.width * across).rounded()), Int((area.height * down).rounded()))
        guard width > 0, height > 0, width * height <= 4_000_000 else { return false }
        let cover = track.flatMap(app.catalog.art).map { ObjectIdentifier($0).hashValue } ?? 0
        let key = "\(name)|\(width)|\(height)|\(drawing.text.hashValue)|\(cover)" as NSString
        var image = stills.object(forKey: key)
        if image == nil {
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: across, y: -down)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            let inner = rect.offsetBy(dx: -clip.minX, dy: -clip.minY)
            draw(drawing.steps, in: inner, clip: R(origin: .zero, size: clip.size), context, track)
            NSGraphicsContext.restoreGraphicsState()
            image = context.makeImage()
            if let image { stills.setObject(image, forKey: key, cost: width * height * 4) }
        }
        guard let image else { return false }
        cg.saveGState()
        cg.translateBy(x: area.minX, y: area.maxY)
        cg.scaleBy(x: 1, y: -1)
        cg.interpolationQuality = .none
        cg.draw(image, in: R(0, 0, area.width, area.height))
        cg.restoreGState()
        return true
    }

    private func font(_ name: Any?, _ size: CGFloat) -> NSFont {
        let theme = SkinTheme.current
        let name = name as? String ?? ""
        return theme.fonts[name]?.sized(size) ?? theme.font(.text, size)
            ?? NSFont(name: name == "bold" ? "Arial-BoldMT" : "ArialMT", size: size) ?? .systemFont(ofSize: size)
    }

    private func draw(_ steps: [[Any]], in rect: R, clip: R, _ cg: CGContext, _ track: Track?) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.clip(to: clip)
        cg.translateBy(x: rect.minX, y: rect.minY)
        var ink = NSColor.white
        var ramp: (NSGradient, P, P)?
        var reach: CGFloat?
        var width: CGFloat = 1
        var depth = 0
        let start = CACurrentMediaTime()
        defer { noteTime(CACurrentMediaTime() - start) }
        func paint(_ path: NSBezierPath) {
            guard let (colors, a, b) = ramp else {
                path.paint(ink)
                return
            }
            path.clipped {
                let options: NSGradient.DrawingOptions = [.drawsBeforeStartingLocation, .drawsAfterEndingLocation]
                if let reach {
                    colors.draw(fromCenter: a, radius: 0, toCenter: a, radius: reach, options: options)
                } else {
                    colors.draw(from: a, to: b, options: options)
                }
            }
        }
        for step in steps {
            guard let kind = step.first as? String else { continue }
            if !SkinPreview.isRequested, CACurrentMediaTime() - start > Self.longest { break }
            let n = step.dropFirst().map { CGFloat(($0 as? Double) ?? 0) }
            func has(_ count: Int) -> Bool { n.count >= count && n.allSatisfy(\.isFinite) }
            func color(_ index: Int) -> NSColor? {
                (step[index] as? String).flatMap(SkinTheme.color)
            }
            switch kind {
            case "color" where step.count > 2:
                ink = (color(1) ?? .white).withAlphaComponent(min(1, max(0, n[1])))
                ramp = nil
            case "gradient" where step.count > 5:
                let colors = (step[1] as? [String] ?? []).compactMap(SkinTheme.color)
                if colors.count > 1, let gradient = NSGradient(colors: colors) {
                    ramp = (gradient, P(x: n[1], y: n[2]), P(x: n[3], y: n[4]))
                    reach = nil
                }
            case "radial" where step.count > 4:
                let colors = (step[1] as? [String] ?? []).compactMap(SkinTheme.color)
                if colors.count > 1, let gradient = NSGradient(colors: colors) {
                    ramp = (gradient, P(x: n[1], y: n[2]), .zero)
                    reach = max(0.1, n[3])
                }
            case "width" where has(1): width = max(0.1, n[0])
            case "rect" where has(4): paint(NSBezierPath(rect: R(n[0], n[1], n[2], n[3])))
            case "box" where has(4): NSBezierPath(rect: R(n[0], n[1], n[2], n[3])).edge(ink, width)
            case "circle" where has(3):
                paint(NSBezierPath(ovalIn: R(n[0] - n[2], n[1] - n[2], 2 * n[2], 2 * n[2])))
            case "ring" where has(3):
                NSBezierPath(ovalIn: R(n[0] - n[2], n[1] - n[2], 2 * n[2], 2 * n[2])).edge(ink, width)
            case "line" where has(4): line(n[0], n[1], n[2], n[3], ink, width)
            case "path" where step.count > 3:
                let points = (step[1] as? [Double] ?? []).map { CGFloat($0) }
                guard points.count >= 4, points.count <= 40_000 else { continue }
                let path = NSBezierPath()
                path.lineJoinStyle = .round
                path.move(to: P(x: points[0], y: points[1]))
                for i in stride(from: 2, to: points.count - 1, by: 2) {
                    path.line(to: P(x: points[i], y: points[i + 1]))
                }
                if n[1] != 0 { path.close() }
                if n[2] != 0 { paint(path) } else { path.edge(ink, width) }
            case "round" where has(5): paint(rounded(R(n[0], n[1], max(0, n[2]), max(0, n[3])), max(0, n[4])))
            case "arc" where has(5):
                let path = NSBezierPath()
                path.appendArc(
                    withCenter: P(x: n[0], y: n[1]), radius: max(0, n[2]), startAngle: n[3] - 90, endAngle: n[4] - 90)
                path.edge(ink, width)
            case "shape" where step.count > 5:
                guard let source = step[1] as? String, let path = SkinShape.path(source) else { continue }
                var place = CGAffineTransform(translationX: n[1], y: n[2]).scaledBy(x: n[3], y: n[3])
                guard n[3].isFinite, let placed = path.copy(using: &place) else { continue }
                let shape = NSBezierPath(cgPath: placed)
                if n[4] != 0 { paint(shape) } else { shape.edge(ink, width) }
            case "clip" where has(5): rounded(R(n[0], n[1], max(0, n[2]), max(0, n[3])), max(0, n[4])).addClip()
            case "shadow" where step.count > 5:
                guard let shade = color(1), n[1...].allSatisfy(\.isFinite) else {
                    cg.setShadow(offset: .zero, blur: 0, color: nil)
                    continue
                }
                let matrix = cg.deviceMatrix
                let zoom = hypot(matrix.a, matrix.b)
                cg.setShadow(
                    offset: CGSize(width: n[2] * zoom, height: -n[3] * zoom), blur: min(200, max(0, n[1])) * zoom,
                    color: shade.withAlphaComponent(min(1, max(0, n[4]))).cgColor)
            case "text" where step.count > 7:
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byTruncatingTail
                let text = NSAttributedString(
                    string: String((step[1] as? String ?? "").prefix(500)),
                    attributes: [
                        .font: font(step[6], min(400, max(1, n[3]))), .foregroundColor: ink, .paragraphStyle: style,
                    ])
                let size = text.size()
                let room = n[6] > 0 ? min(n[6], ceil(size.width) + 1) : ceil(size.width) + 1
                let start = n[1] + (n[6] > 0 ? (n[6] - room) * n[4] : -room * n[4])
                guard start.isFinite, n[2].isFinite else { continue }
                text.draw(in: R(start, n[2], room, ceil(size.height)))
            case "video" where has(5):
                Surface.painting?.drawVideo(in: R(n[0], n[1], max(1, n[2]), max(1, n[3])), of: track, radius: n[4])
            case "visualizer" where step.count > 6:
                let size = NSSize(width: max(1, n[2]), height: max(1, n[3]))
                if let image = app.visuals.picture(step[6] as? String, size) {
                    drawPicture(image, in: R(origin: P(x: n[0], y: n[1]), size: size), radius: n[4])
                }
            case "cover" where has(6):
                let songs = app.prefs.queue.tracks
                let song = n[5] < 0 ? track : songs.indices.contains(Int(n[5])) ? songs[Int(n[5])] : nil
                guard let song, let image = app.catalog.art(song) else { continue }
                let r = R(n[0], n[1], max(1, n[2]), max(1, n[3]))
                rounded(r, max(0, n[4])).clipped {
                    let side = min(image.size.width / r.width, image.size.height / r.height)
                    let from = NSSize(width: r.width * side, height: r.height * side)
                    image.draw(
                        in: r,
                        from: R((image.size.width - from.width) / 2, (image.size.height - from.height) / 2, from.width, from.height),
                        operation: .sourceOver, fraction: 1, respectFlipped: true,
                        hints: [.interpolation: NSImageInterpolation.high.rawValue])
                }
            case "image" where step.count > 5:
                let art = SkinTheme.current.art[step[1] as? String ?? ""]
                art?.draw(in: R(n[1], n[2], max(1, n[3]), max(1, n[4])), ink: ink)
            case "blend": cg.setBlendMode(n.first == 1 ? .plusLighter : .normal)
            case "alpha" where has(1): cg.setAlpha(min(1, max(0, n[0])))
            case "push" where depth < 100:
                cg.saveGState()
                depth += 1
            case "pop" where depth > 0:
                cg.restoreGState()
                depth -= 1
            case "move" where has(2): cg.translateBy(x: n[0], y: n[1])
            case "turn" where has(1): cg.rotate(by: n[0] * .pi / 180)
            case "zoom" where has(2): cg.scaleBy(x: n[0], y: n[1])
            default: break
            }
        }
        while depth > 0 {
            cg.restoreGState()
            depth -= 1
        }
    }

    // The engine's own time limit covers the script but not what it asks the player to draw.
    private static let longest = 0.5
    private func noteTime(_ time: Double) {
        guard running, !SkinPreview.isRequested else { return }
        if time > 0.1 { slowDrawings += 1 }
        guard time > Self.longest || slowDrawings > 60 else { return }
        report("its drawings take too long")
        running = false
        painters = []
    }

    private static let prelude = """
        delete globalThis.WebAssembly;
        delete globalThis.SharedArrayBuffer;
        (() => {
          const act = __act, tracks = __tracks, measure = __measure, place = __place, words = __lyrics;
          delete globalThis.__act; delete globalThis.__tracks; delete globalThis.__measure;
          delete globalThis.__place; delete globalThis.__lyrics;
          const state = {}, handlers = [], timers = new Map(), canvases = {};
          let now = 0, ids = 0, live = false, kept = false;
          const player = {};
          for (const key of ["status", "title", "artist", "song", "position", "duration", "volume", "balance",
            "muted", "appleMusic", "hasVideo", "lyric", "lyricsOffset", "shuffle", "repeat", "eq", "gains", "index", "count", "levels", "peaks", "wave", "bass",
            "mid", "treble", "level"])
            Object.defineProperty(player, key, { get: () => { live = true; return state[key]; }, enumerable: true });
          Object.assign(player, {
            do: name => act("do", name), seek: s => act("seek", s), setVolume: v => act("volume", v),
            setBalance: v => act("balance", v), setGain: (band, db) => act("gain", [band, db]),
            playTrack: i => act("track", i), setLyricsOffset: seconds => act("lyricsOffset", seconds),
            search: (text = "", where = "youtube") => act("search", [String(text), where]), message: text => act("message", String(text)),
            on(event, name, fn) {
              if (typeof name === "function") { fn = name; name = ""; }
              handlers.push({ event, name, fn });
            }
          });
          Object.defineProperty(player, "tracks", { get: () => tracks() });
          let lines = [], edition;
          Object.defineProperty(player, "lyrics", { get: () => {
            live = true;
            if (edition !== state.lyricsEdition) { edition = state.lyricsEdition; lines = words(); }
            return lines;
          } });
          globalThis.player = player;
          const moves = new Map();
          const eases = {
            linear: x => x, in: x => x * x * x, out: x => 1 - (1 - x) ** 3,
            inOut: x => x < 0.5 ? 4 * x ** 3 : 1 - (2 - 2 * x) ** 3 / 2,
            back: x => 1 + 2.7 * (x - 1) ** 3 + 1.7 * (x - 1) ** 2,
            elastic: x => x <= 0 ? 0 : x >= 1 ? 1 : 2 ** (-10 * x) * Math.sin((x * 10 - 0.75) * 2.0944) + 1,
            bounce: x => {
              for (const [end, at, low] of [[1, 0, 0], [2, 1.5, 0.75], [2.5, 2.25, 0.9375], [2.75, 2.625, 0.984375]])
                if (x < end / 2.75) return 7.5625 * (x - at / 2.75) ** 2 + low;
              return 1;
            }
          };
          globalThis.part = (name, win = "player") => {
            const set = options => {
              for (const key in options) moves.delete(win + "|" + name + "|" + key);
              act("part", [win, name, options]); return self;
            };
            const self = {
              set, show: () => set({ visible: true }), hide: () => set({ visible: false }),
              move: (x, y) => set({ x, y }), resize: (width, height) => set({ width, height }),
              text: text => set({ text: String(text) }), opacity: opacity => set({ opacity }),
              turn: turn => set({ turn }), scale: scale => set({ scale }), frame: frame => set({ frame }),
              animate: (to, seconds = 0.3, ease = "inOut", done) => {
                const box = place(win, name) ?? {}, keys = Object.keys(to).filter(key => typeof to[key] === "number");
                keys.forEach((key, i) => moves.set(win + "|" + name + "|" + key, {
                  win, name, key, from: box[key] ?? 0, to: to[key], start: now, seconds: Math.max(0.001, seconds),
                  ease: typeof ease === "function" ? ease : eases[ease] ?? eases.inOut, done: i ? null : done
                }));
                return self;
              }
            };
            Object.defineProperty(self, "box", { get: () => place(win, name) ?? null });
            return self;
          };
          globalThis.draw = (names, fn) => {
            for (const name of [names].flat()) { canvases[name] = fn; act("draw", String(name)); }
          };
          globalThis.measure = (text, size = 10, font = "") => measure(String(text), size, String(font));
          globalThis.after = (seconds, fn) => { timers.set(++ids, { at: now + seconds, fn }); return ids; };
          globalThis.every = (seconds, fn) => {
            seconds = Math.max(0.03, seconds);
            timers.set(++ids, { at: now + seconds, every: seconds, fn }); return ids;
          };
          globalThis.cancel = id => timers.delete(id);
          globalThis.sound = name => act("sound", name);
          globalThis.log = (...items) => act("log", items.map(i =>
            typeof i === "object" ? JSON.stringify(i) : String(i)).join(" "));
          globalThis.console = { log, warn: log, error: log };
          let steps = [];
          let bad = null;
          const add = (...step) => {
            if (step.some(value => value === undefined || typeof value === "number" && !Number.isFinite(value)
              || typeof value === "object" && !Array.isArray(value))) bad ??= step[0];
            if (steps.length < 20000) steps.push(step);
            return g;
          };
          const g = {
            color: (hex, alpha = 1) => add("color", hex, alpha),
            gradient: (colors, x1, y1, x2, y2) => add("gradient", colors, x1, y1, x2, y2),
            width: n => add("width", n), rect: (x, y, w, h) => add("rect", x, y, w, h),
            box: (x, y, w, h) => add("box", x, y, w, h), circle: (x, y, r) => add("circle", x, y, r),
            ring: (x, y, r) => add("ring", x, y, r), line: (a, b, c, d) => add("line", a, b, c, d),
            path: (points, { close = false, fill = false } = {}) =>
              add("path", points.flat(), close ? 1 : 0, fill ? 1 : 0),
            radial: (colors, x, y, r) => add("radial", colors, x, y, r),
            round: (x, y, w, h, r = 4) => add("round", x, y, w, h, r),
            arc: (x, y, r, from, to) => add("arc", x, y, r, from, to),
            shape: (path, { x = 0, y = 0, scale = 1, fill = true } = {}) =>
              add("shape", String(path), x, y, scale, fill ? 1 : 0),
            clip: (x, y, w, h, r = 0) => add("clip", x, y, w, h, r),
            shadow: (hex = "", blur = 0, x = 0, y = 0, alpha = 1) => add("shadow", String(hex), blur, x, y, alpha),
            cover: (x, y, w, h, r = 0, index = -1) => add("cover", x, y, w, h, r, index),
            video: (x, y, w, h, r = 0) => add("video", x, y, w, h, r),
            visualizer: (x, y, w, h, r = 0, name = "") => add("visualizer", x, y, w, h, r, String(name)),
            content: () => { kept = true; return g; },
            text: (text, x, y, size = 10, options = "left") => {
              const { align = "left", font = "", width = 0 } = typeof options === "string" ? { align: options } : options;
              return add("text", String(text), x, y, size, align === "center" ? 0.5 : align === "right" ? 1 : 0,
                String(font), width);
            },
            image: (name, x, y, w, h) => add("image", name, x, y, w, h),
            glow: on => add("blend", on === false ? 0 : 1), alpha: n => add("alpha", n),
            push: () => add("push"), pop: () => add("pop"), move: (x, y) => add("move", x, y),
            turn: d => add("turn", d), zoom: (x, y = x) => add("zoom", x, y)
          };
          const hide = (name, value) => Object.defineProperty(globalThis, name, { value });
          let song, status;
          const hears = (h, event, name) => h.event === event && (!h.name || h.name === name);
          const fire = (event, name, ...values) => {
            let ran = false;
            for (const h of handlers) if (hears(h, event, name)) {
              ran = true;
              if (values.length && event !== "click") h.fn(...values, name); else h.fn(name, ...values);
            }
            return ran;
          };
          hide("__listens", (event, name) => handlers.some(h => hears(h, event, name)));
          hide("__state", next => Object.assign(state, next));
          hide("__fire", fire);
          hide("__tick", time => {
            now = time;
            let ran = false;
            if (song !== state.song) { song = state.song; ran = fire("track", song) || ran; }
            if (status !== state.status) { status = state.status; ran = fire("status", status) || ran; }
            for (const [id, timer] of [...timers]) if (timer.at <= now) {
              if (timer.every) timer.at = now + timer.every; else timers.delete(id);
              ran = true;
              timer.fn();
            }
            const settled = [];
            for (const [id, move] of [...moves]) {
              const x = Math.min(1, (now - move.start) / move.seconds);
              act("part", [move.win, move.name, { [move.key]: move.from + (move.to - move.from) * move.ease(x) }]);
              if (x >= 1) { moves.delete(id); if (move.done) settled.push(move.done); }
            }
            for (const done of settled) { ran = true; done(); }
            return fire("tick", "") || ran;
          });
          hide("__draw", (name, w, h, time, text) => {
            const fn = canvases[name];
            if (!fn) return undefined;
            const s = JSON.parse(text);
            steps = []; live = kept = false; bad = null;
            if (name.startsWith("canvas.")) {
              fn(g, w, h, time, s);
              live = true;
            } else {
              s.width = w; s.height = h;
              Object.defineProperty(s, "time", { get: () => { live = true; return time; } });
              fn(g, s);
            }
            return JSON.stringify([live, kept, steps, bad]);
          });
        })();
        """
}
