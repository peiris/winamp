import AppKit

// Unlit cells visible through the glass of the player and library displays.
func lcdGrid(_ r: R, inset: CGFloat) {
    let grid = NSBezierPath()
    for y in stride(from: r.minY + inset, to: r.maxY - inset + 0.6, by: 2.5) {
        grid.move(to: P(x: r.minX + inset, y: y))
        grid.line(to: P(x: r.maxX - inset, y: y))
    }
    grid.setLineDash([0.1, 2.4], count: 2, phase: 0)
    grid.edge(NSColor(0x060b24, .display).withAlphaComponent(0.32), 1.02)
}

extension PlayerView {
    func paintDisplay() {
        let r = R(7, 47, w - 61, 77)
        let art = SkinTheme.current.paint("display", in: r, colors: [.display, .digits]) != .none
        let screen = rounded(r.insetBy(dx: 2.65, dy: 2.65), 11.75)
        if !art {
            screen.clipped {
                screen.metal([0x314e84, 0x31508a, 0x1a3872, 0x274584, 0x071b49], .display)
            }
            Hardware.bezel.draw(r, radius: 14.5)
        }
        screen.clipped {
            if !art {
                let lower = R(r.minX, 97, r.width, 25)
                if SkinTheme.current.isPreset {
                    gradient(lower, 0x1d386d, 0x0b2046, .ticker)
                } else {
                    fill(lower, NSColor(0x000c2a).withAlphaComponent(0.40))
                }
                lcdGrid(r, inset: 5.5)
                line(13, 96.85, r.maxX - 5, 96.85, NSColor(0x395991, .display), 0.6)
            }
            drawClock()
            paintFormat()
            let vis = R(w - 168, 61, 89, 30)
            ornament("spectrumGrid", in: vis.insetBy(dx: -3.5, dy: -1), colors: [.digits]) {
                for step in 0...5 {
                    let y = vis.minY + CGFloat(step) * 6
                    line(
                        vis.minX - 3.5, y, vis.maxX + 3.5, y,
                        NSColor(0x99b7ec, .digits).withAlphaComponent(0.15), 0.55)
                    for x in [vis.minX - 3.5, vis.maxX + 2.5] {
                        line(x, y, x + 1, y, NSColor(0x90afe3, .digits), 0.8)
                    }
                }
            }
            drawScope(vis)
            hit("visual", vis.insetBy(dx: -3.5, dy: -3.5))
            ticker(R(18, 97, w - 78, 20.5))
            hit("info", R(12, 96, w - 66, 25))
        }
    }

    private func paintFormat() {
        let d = app.deck
        let sourceAudio = app.usingHLS ? nil : app.source
        let rate =
            d.map { String(Int($0.rate / 1000)) } ?? sourceAudio?.sampleRate.map { String($0 / 1000) } ?? "–"
        let kb = d.map { String($0.kbps) } ?? sourceAudio?.kbps.map(String.init) ?? "–"
        for (name, value, left) in [("KBPS", kb, 122.5), ("KHZ", rate, 182.5)] {
            let x = CGFloat(left)
            let tag = R(x + 25, 65, name == "KHZ" ? 18 : 23, 8)
            let whole = R(x, 65, tag.maxX - x, 8)
            let face = SkinTheme.current.paint(
                "badge", name.lowercased(), in: whole, colors: [.digits, .display], ink: .lcdInk,
                state: ["text": value, "unit": name])
            guard SkinTheme.current.keepsStandard(face, "badge", name.lowercased()) else { continue }
            SkinType.micro(name, in: R(x, 65, 19, 8), ink: NSColor(0xffffff, .digits))
            rounded(tag, 0.9).paint(NSColor(0xe7f0ff, .digits))
            SkinType.micro(
                value, in: tag, ink: NSColor(0x102653, .display).legible(on: NSColor(0xe7f0ff, .digits)))
        }
        let source: String
        if let deck = d {
            source = deck.isLive ? "STREAM" : deck.channels == 1 ? "MONO" : "STEREO"
        } else {
            source =
                app.current?.youtube != nil
                ? "YOUTUBE"
                : app.current?.netease != nil ? "NETEASE" : app.current?.url.isFileURL == false ? "STREAM" : "STEREO"
        }
        let badge = R(121, 77, 50.5, 11)
        ornament("badge", "channels", in: badge, colors: [.digits, .display], state: ["text": source]) {
            let blue = NSColor(0x102653, .display).legible(on: NSColor(0xe7f0ff, .digits))
            rounded(badge, 1.55).paint(NSColor(0xe1ebff, .digits))
            let stereo = source == "STEREO"
            if stereo || source == "MONO" {
                for x in stereo ? [125.3, 129.5] : [129.5] {
                    NSBezierPath(ovalIn: R(x, 79.85, 4.7, 4.7)).edge(blue, 0.8)
                }
            }
            SkinType.micro(source, in: stereo || source == "MONO" ? R(135.5, 77, 35, 11) : badge, ink: blue)
        }
        let muted = NSColor(0x91b6fa, .digits).withAlphaComponent(0.18)
        let lit = NSColor(0xffffff, .digits)
        let eq = R(230.5, 65, 13, 8)
        ornament("badge", "eq", in: eq, on: app.prefs.eq, colors: [.digits], state: ["text": "EQ"]) {
            SkinType.micro("EQ", in: eq, ink: app.prefs.eq ? lit : muted)
        }
        let loop = app.prefs.queue.loop
        ornament(
            "badge", "repeat", in: R(213, 76.5, 16, 16), on: loop > 0, colors: [.digits], state: ["single": loop == 2]
        ) {
            repeatGlyph(P(x: 221, y: 84.5), loop > 0 ? lit : muted, single: loop == 2, on: loop > 0)
        }
        let shuffled = app.prefs.queue.shuffle
        ornament("badge", "shuffle", in: R(231, 76.5, 16, 16), on: shuffled, colors: [.digits]) {
            shuffleGlyph(P(x: 239, y: 84.5), shuffled ? lit : muted, on: shuffled)
        }
        hit("eq", R(230.5, 62.5, 18, 13))
        hit("repeat", R(212.5, 75.5, 18, 14.5))
        hit("shuffle", R(230.5, 75.5, 18, 14.5))
    }
}

// Any window of a skin can show the time and the title.
extension Surface {
    func drawClock(in frame: R, ink: NSColor?, part: SkinLayout.Part) {
        guard !customClock(frame, ink) else {
            hit("time", frame)
            return
        }
        if let font = part.font.flatMap({ SkinTheme.current.fonts[$0] }) ?? SkinTheme.current.face(.clock) {
            let line = SkinLine(
                clockShown, font: font, size: part.size ?? frame.height * 0.8, height: frame.height)
            let room = frame.width - line.width
            let x = part.align == .right ? room : part.align == .left ? 0 : room / 2
            line.draw(
                x: frame.minX + x, midY: frame.midY,
                ink: (ink ?? NSColor(0xeaf4ff, .digits)).withAlphaComponent(clockDim ? 0.28 : 1))
            hit("time", frame)
            mark(nil, frame, [.digits])
            return
        }
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let source = R(19, 63.5, 98.5, 24)
        let scale = min(frame.width / source.width, frame.height / source.height)
        cg.saveGState()
        cg.translateBy(x: frame.midX - source.midX * scale, y: frame.midY - source.midY * scale)
        cg.scaleBy(x: scale, y: scale)
        drawClock(ink: ink)
        cg.restoreGState()
        hits.removeLast()
        hit("time", frame)
    }

    private func customClock(_ r: R, _ ink: NSColor?) -> Bool {
        let art = SkinTheme.current.paint(
            "clock", in: r, colors: [.digits], ink: ink ?? NSColor(0xffffff, .digits),
            state: ["text": clockShown, "dim": clockDim, "seconds": app.elapsed])
        return !SkinTheme.current.keepsStandard(art, "clock")
    }
    private var clockDim: Bool {
        app.status == .paused && Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) > 0.6
    }
    private var clockShown: String {
        let remaining = app.prefs.remaining && app.duration > 0
        return (remaining ? "-" : "")
            + clockText(remaining ? max(0, app.duration - app.elapsed) : app.elapsed)
    }

    func drawClock(ink custom: NSColor? = nil) {
        let bright = custom ?? NSColor(0xffffff, .digits)
        let remaining = app.prefs.remaining && app.duration > 0
        let time = remaining ? max(0, app.duration - app.elapsed) : app.elapsed
        let digits = clockText(time).suffix(time < 600 ? 4 : 6)
        let dim = clockDim
        let ink = (custom ?? NSColor(0xeaf4ff, .digits)).withAlphaComponent(dim ? 0.28 : 1)
        let status = P(x: 33.5, y: 75.0)
        let name = ["playing", "paused", "stopped", "loading"].first { app.skinCondition($0, in: self) }
        ornament("status", name, in: R(28, 71, 11, 12), colors: [.digits]) {
            switch app.status {
            case .playing:
                triangle(status, width: 7, height: 6.5, direction: P(x: 1, y: 0), ink: bright)
            case .paused: for x in [30.0, 33.5] { fill(R(x, 73, 2.15, 8.5), bright) }
            case .loading:
                for x in [29.0, 32.5, 36.0] { rounded(R(x, 77, 2.15, 2.15), 1).paint(bright) }
            case .stopped: rounded(R(30, 74.0, 6, 6), 0.55).paint(bright)
            }
        }
        guard !customClock(R(40, 63.5, 78, 26), custom) else {
            hit("time", R(31, 62.5, 84, 31))
            return
        }
        if let font = SkinTheme.current.face(.clock) {
            let line = SkinLine(clockShown, font: font, size: 21.5, height: 21.5)
            line.draw(x: max(41, 110.5 - line.width), midY: 77, ink: ink)
            hit("time", R(31, 62.5, 84, 31))
            return
        }
        if remaining { line(20.5, 77, 25, 77, ink, 1.6) }
        var x: CGFloat = digits.count > 5 ? 39.5 : digits.count == 4 ? 43 : 41
        for ch in digits {
            if let n = ch.wholeNumberValue {
                digit(n, x: x, ink: ink)
                x += digits.count > 5 ? 14.15 : 15.5
            } else {
                for y in [72.0, 81.0] { rounded(R(x + 0.4, y, 2.65, 2.65), 1.3).paint(ink) }
                x += 6
            }
        }
        hit("time", R(31, 62.5, 84, 31))
        mark(nil, R(31, 62.5, 84, 31), [.digits])
    }

    private func digit(_ n: Int, x: CGFloat, ink: NSColor) {
        let bits = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f][n]
        let dark = NSColor(0x91b6fa, .digits).withAlphaComponent(0.11)
        for (i, a, b, c, d) in [
            (0, 1.45, 0.0, 11.0, 0.0), (1, 11.3, 0.7, 11.3, 9.25), (2, 11.3, 10.55, 11.3, 19.1),
            (3, 1.45, 20.0, 11.0, 20.0), (4, 0.95, 10.55, 0.95, 19.1), (5, 0.95, 0.7, 0.95, 9.25),
            (6, 1.45, 9.9, 11.0, 9.9),
        ] {
            let horizontal = b == d
            let length = horizontal ? c - a : d - b
            func point(_ u: CGFloat, _ v: CGFloat) -> P {
                P(x: x + a + (horizontal ? u : v), y: 66 + b + (horizontal ? v : u))
            }
            let path = polygon([
                point(0, 0), point(1.1, -1.1), point(length - 1.1, -1.1), point(length, 0),
                point(length - 1.1, 1.1), point(1.1, 1.1),
            ])
            path.paint(bits & (1 << i) != 0 ? ink : dark)
        }
    }

    func ticker(_ r: R, compact: Bool = false, ink custom: NSColor? = nil, part: SkinLayout.Part? = nil) {
        let shaded = compact || (self as? PlayerView)?.shaded == true
        var title = app.nowPlaying ?? "WINAMP"
        if let duration = app.current?.duration, duration > 0 {
            let suffix = " (" + trackTime(duration) + ")"
            if !title.hasSuffix(suffix) { title += suffix }
        }
        if app.status == .loading { title = "Connecting • " + title }
        let look = "\(SkinTheme.current.id) \(r.height) \(shaded)"
        func line(_ text: String) -> TickerLine {
            TickerLine(
                text, shaded: shaded, role: .title,
                font: part?.font.flatMap { SkinTheme.current.fonts[$0] }, size: part?.size, height: r.height)
        }
        if app.messageUntil > Date() {
            title = app.message
        } else if app.lyrics.showing, !SkinTheme.current.showsLyrics {
            let key = "\(look) \(r.width) \(app.lyrics.edition)"
            if lyricParts.key != key {
                lyricParts = LyricParts(key: key, lines: app.lyrics.lines, width: r.width, make: line)
            }
            title = lyricParts.text(at: app.lyrics.time) ?? title
        }
        if title != tickerLine.title || look != tickerLook {
            titleStart = Date()
            tickerLook = look
            tickerLine = line(title)
        }
        tickerOverflows = tickerLine.width > r.width
        let color = custom ?? NSColor(0xffffff, shaded ? .shadeInk : .tickerInk)
        let face = SkinTheme.current.paint(
            "title", in: r, colors: shaded ? [.shadeInk] : [.tickerInk, .ticker], ink: color,
            state: ["text": title, "scroll": app.prefs.scrollTitle])
        guard SkinTheme.current.keepsStandard(face, "title") else { return }
        let scroll = tickerOverflows && app.prefs.scrollTitle
        let span = tickerLine.width + (shaded ? 29 : 43)
        let shift = scroll ? max(0, -titleStart.timeIntervalSinceNow - 1.1) * 36 : 0
        let x =
            r.minX + (part?.align == .left ? 0 : max(0, (r.width - tickerLine.width) / 2))
            - shift.truncatingRemainder(dividingBy: span)
        NSBezierPath(rect: r).clipped {
            tickerLine.draw(x: x, midY: r.midY, ink: color)
            if scroll && x + span < r.maxX { tickerLine.draw(x: x + span, midY: r.midY, ink: color) }
        }
    }
}
