import AppKit

// Unlit cells visible through the glass of the player and library displays.
func lcdGrid(_ r: R, inset: CGFloat) {
    let grid = NSBezierPath()
    for y in stride(from: r.minY + inset, to: r.maxY - inset + 0.6, by: 2.0) {
        grid.move(to: P(x: r.minX + inset, y: y))
        grid.line(to: P(x: r.maxX - inset, y: y))
    }
    grid.setLineDash([0.08, 1.92], count: 2, phase: 0)
    grid.edge(NSColor(0x060b24, .display).withAlphaComponent(0.32), 1.02)
}

extension PlayerView {
    func paintDisplay() {
        let r = R(6, 39, w - 51, 64)
        let art = SkinTheme.current.paint("display", in: r, colors: [.display, .digits]) != .none
        let screen = rounded(r.insetBy(dx: 2.2, dy: 2.2), 9.8)
        if !art {
            screen.clipped {
                screen.metal([0x314e84, 0x31508a, 0x1a3872, 0x274584, 0x071b49], .display)
            }
            Hardware.bezel.draw(r, radius: 12)
        }
        screen.clipped {
            if !art {
                let lower = R(r.minX, 81, r.width, 21)
                if SkinTheme.current.isPreset {
                    gradient(lower, 0x1d386d, 0x0b2046, .ticker)
                } else {
                    fill(lower, NSColor(0x000c2a).withAlphaComponent(0.40))
                }
                lcdGrid(r, inset: 4.6)
                line(11, 80.7, r.maxX - 4, 80.7, NSColor(0x395991, .display), 0.6)
            }
            drawClock()
            paintFormat()
            let vis = R(w - 137, 51, 71, 25)
            for step in 0...5 {
                let y = vis.minY + CGFloat(step) * 5
                line(
                    vis.minX - 3, y, vis.maxX + 3, y, NSColor(0x99b7ec, .digits).withAlphaComponent(0.15),
                    0.55)
                for x in [vis.minX - 3, vis.maxX + 2] {
                    line(x, y, x + 1, y, NSColor(0x90afe3, .digits), 0.8)
                }
            }
            drawScope(vis)
            hit("visual", vis.insetBy(dx: -3, dy: -3))
            ticker(R(15, 81, w - 65, 17))
            hit("info", R(10, 80, w - 55, 21))
        }
    }

    private func paintFormat() {
        let d = app.deck
        let sourceAudio = app.usingHLS ? nil : app.source
        let rate =
            d.map { String(Int($0.rate / 1000)) } ?? sourceAudio?.sampleRate.map { String($0 / 1000) } ?? "–"
        let kb = d.map { String($0.kbps) } ?? sourceAudio?.kbps.map(String.init) ?? "–"
        for (name, value, left) in [("KBPS", kb, 102), ("KHZ", rate, 152)] {
            let x = CGFloat(left)
            SkinType.micro(name, in: R(x, 54, 16, 7), ink: NSColor(0xffffff, .digits))
            let tag = R(x + 21, 54, name == "KHZ" ? 15 : 19, 7)
            rounded(tag, 0.9).paint(NSColor(0xe7f0ff, .digits))
            SkinType.micro(
                value, in: tag, ink: NSColor(0x102653, .display).legible(on: NSColor(0xe7f0ff, .digits)))
        }
        let source: String
        if let deck = d {
            source = deck.file.processingFormat.channelCount == 1 ? "MONO" : "STEREO"
        } else {
            source =
                app.current?.youtube != nil
                ? "YOUTUBE" : app.current?.url.isFileURL == false ? "STREAM" : "STEREO"
        }
        let badge = R(101, 64, 42, 9)
        let blue = NSColor(0x102653, .display).legible(on: NSColor(0xe7f0ff, .digits))
        rounded(badge, 1.3).paint(NSColor(0xe1ebff, .digits))
        let stereo = source == "STEREO"
        if stereo || source == "MONO" {
            for x in stereo ? [104.4, 107.9] : [107.9] {
                NSBezierPath(ovalIn: R(x, 66.55, 3.9, 3.9)).edge(blue, 0.8)
            }
        }
        SkinType.micro(source, in: stereo || source == "MONO" ? R(113, 64, 29, 9) : badge, ink: blue)
        let muted = NSColor(0x91b6fa, .digits).withAlphaComponent(0.18)
        SkinType.micro("EQ", in: R(192, 54, 11, 7), ink: app.prefs.eq ? NSColor(0xffffff, .digits) : muted)
        let loop = app.prefs.queue.loop
        repeatGlyph(P(x: 184, y: 70.5), loop > 0 ? NSColor(0xffffff, .digits) : muted, single: loop == 2)
        shuffleGlyph(P(x: 199, y: 70.5), app.prefs.queue.shuffle ? NSColor(0xffffff, .digits) : muted)
        hit("eq", R(192, 52, 15, 11))
        hit("repeat", R(177, 63, 15, 12))
        hit("shuffle", R(192, 63, 15, 12))
    }
}

// Any window of a skin can show the time and the title.
extension Surface {
    func drawClock(in frame: R, ink: NSColor?, part: SkinLayout.Part) {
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
        let source = R(16, 53, 82, 20)
        let scale = min(frame.width / source.width, frame.height / source.height)
        cg.saveGState()
        cg.translateBy(x: frame.midX - source.midX * scale, y: frame.midY - source.midY * scale)
        cg.scaleBy(x: scale, y: scale)
        drawClock(ink: ink)
        cg.restoreGState()
        hits.removeLast()
        hit("time", frame)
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
        let status = P(x: 28, y: 62.5)
        switch app.status {
        case .playing:
            triangle(status, width: 6, height: 5.5, direction: P(x: 1, y: 0), ink: bright)
        case .paused: for x in [25.0, 28.0] { fill(R(x, 61, 1.8, 7), bright) }
        case .loading:
            for x in [24.0, 27.0, 30.0] { rounded(R(x, 64, 1.8, 1.8), 1).paint(bright) }
        case .stopped: rounded(R(25, 61.5, 5, 5), 0.55).paint(bright)
        }
        if let font = SkinTheme.current.face(.clock) {
            let line = SkinLine(clockShown, font: font, size: 18, height: 18)
            line.draw(x: max(34, 92 - line.width), midY: 64, ink: ink)
            hit("time", R(26, 52, 70, 26))
            return
        }
        if remaining { line(17, 64, 21, 64, ink, 1.35) }
        var x: CGFloat = digits.count > 5 ? 33 : digits.count == 4 ? 36 : 34
        for ch in digits {
            if let n = ch.wholeNumberValue {
                digit(n, x: x, ink: ink)
                x += digits.count > 5 ? 11.8 : 13
            } else {
                for y in [60.0, 67.5] { rounded(R(x + 0.4, y, 2.2, 2.2), 1.1).paint(ink) }
                x += 5
            }
        }
        hit("time", R(26, 52, 70, 26))
        mark(nil, R(26, 52, 70, 26), [.digits])
    }

    private func digit(_ n: Int, x: CGFloat, ink: NSColor) {
        let bits = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f][n]
        let dark = NSColor(0x91b6fa, .digits).withAlphaComponent(0.11)
        for (i, a, b, c, d) in [
            (0, 1.2, 0.0, 9.0, 0.0), (1, 9.4, 0.6, 9.4, 7.7), (2, 9.4, 8.8, 9.4, 15.9),
            (3, 1.2, 16.5, 9.0, 16.5), (4, 0.8, 8.8, 0.8, 15.9), (5, 0.8, 0.6, 0.8, 7.7),
            (6, 1.2, 8.25, 9.0, 8.25),
        ] {
            let horizontal = b == d
            let length = horizontal ? c - a : d - b
            func point(_ u: CGFloat, _ v: CGFloat) -> P {
                P(x: x + a + (horizontal ? u : v), y: 55 + b + (horizontal ? v : u))
            }
            let path = polygon([
                point(0, 0), point(0.93, -0.93), point(length - 0.93, -0.93), point(length, 0),
                point(length - 0.93, 0.93), point(0.93, 0.93),
            ])
            path.paint(bits & (1 << i) != 0 ? ink : dark)
        }
    }

    func ticker(_ r: R, compact: Bool = false, ink custom: NSColor? = nil, part: SkinLayout.Part? = nil) {
        let shaded = compact || (self as? PlayerView)?.shaded == true
        var title = app.current?.title ?? "WINAMP"
        if let duration = app.current?.duration, duration > 0 {
            let suffix = " (" + trackTime(duration) + ")"
            if !title.hasSuffix(suffix) { title += suffix }
        }
        if app.status == .loading { title = "Connecting • " + title }
        if app.messageUntil > Date() { title = app.message }
        let look = "\(UInt(bitPattern: ObjectIdentifier(SkinTheme.current))) \(r.height) \(shaded)"
        if title != tickerLine.title || look != tickerLook {
            titleStart = Date()
            tickerLook = look
            tickerLine = TickerLine(
                title, shaded: shaded, role: .title,
                font: part?.font.flatMap { SkinTheme.current.fonts[$0] }, size: part?.size, height: r.height)
        }
        mark(nil, r, shaded ? [.shadeInk] : [.tickerInk, .ticker])
        tickerOverflows = tickerLine.width > r.width
        let scroll = tickerOverflows && app.prefs.scrollTitle
        let span = tickerLine.width + (shaded ? 24 : 36)
        let shift = scroll ? max(0, -titleStart.timeIntervalSinceNow - 1.1) * 30 : 0
        let x =
            r.minX + (part?.align == .left ? 0 : max(0, (r.width - tickerLine.width) / 2))
            - shift.truncatingRemainder(dividingBy: span)
        NSBezierPath(rect: r).clipped {
            let ink = custom ?? NSColor(0xffffff, shaded ? .shadeInk : .tickerInk)
            tickerLine.draw(x: x, midY: r.midY, ink: ink)
            if scroll && x + span < r.maxX { tickerLine.draw(x: x + span, midY: r.midY, ink: ink) }
        }
    }
}
