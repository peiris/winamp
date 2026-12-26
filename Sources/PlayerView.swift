import AppKit

final class PlayerView: Surface {
    var shaded = false
    let themes = ThemeList()
    var configTab = 0 {
        didSet { if configTab == 2 { themes.select(app.prefs.theme) } }
    }
    var showingThemes: Bool { app.prefs.showEQ && !shaded && configTab == 2 }
    var eqFocused = false
    var slider: Double?
    var titleStart = Date()
    var tickerLine = TickerLine("", shaded: false)
    var tickerOverflows = false
    let commands = ["previous", "play", "pause", "stop", "next"]
    var bodyHeight: CGFloat { shaded ? 25 : app.prefs.showEQ ? 280 : 164 }

    override func paint() {
        if shaded {
            paintShade()
            return
        }
        if app.prefs.showEQ { paintConfig() }
        let casePath = rounded(R(0.45, 0.45, w - 0.9, 160.1), 7.4)
        casePath.clipped {
            caseMetal(R(0, 28, w, 133), controlHeight: 41, transport: true)
            paintShelf()
            Hardware.casing.draw(R(0, 21, w, 140.5), radius: 7.7)
            paintDisplay()
            paintTransport()
            paintSeek()
            paintSideControls()
            paintVolume()
            paintLinks()
            paintBolt()
            grip(R(w - 18, 143, 17, 17))
            hit("resize", R(w - 18, 143, 18, 18))
        }
        casePath.edge(NSColor(0x111725), 0.95)
        titlebar("WINAMP", "quit", controls: true)
        menubar(["File", "Play", "Options", "View", "Help"])
        SkinType.micro("VIDEO/VIS", in: R(w - 41, 24, 35, 7), ink: .menuInk)
        let flap = rounded(R(w - 42, 27, 37, 22), 8)
        NSBezierPath(rect: R(w - 43, 33.9, 39, 17)).clipped {
            flap.metal([0xffffff, 0xf5f6fa, 0xc4cad6])
            flap.edge(NSColor(0x242a36), 0.9)
        }
        flapKey("video", P(x: w - 23.5, y: 41.5), up: app.video.isVisible)
        hit("video", R(w - 45, 19, 43, 31))
        SkinType.micro(
            "CONFIG", in: R(w - 80, 140, 41, 7),
            ink: NSColor(0, .config).legible(on: NSColor(0xdadfe9, .shelf)))
        if !app.prefs.showEQ {
            let tab = rounded(R(w - 78, 149.8, 37, 12.5), 6)
            tab.metal([0x697385, 0xe3e7ef, 0xc4cad6])
            tab.edge(NSColor(0x161c28), 0.85)
            flapKey("config", P(x: w - 59.5, y: 156), up: false)
        }
        hit("config", R(w - 80, 138, 40, 24))
    }

    private func paintShelf() {
        let panel = NSBezierPath()
        panel.move(to: P(x: 135, y: 162))
        panel.curve(
            to: P(x: 171, y: 130.5), controlPoint1: P(x: 162, y: 161), controlPoint2: P(x: 149, y: 130.5))
        panel.line(to: P(x: w, y: 130.5))
        panel.line(to: P(x: w, y: 162))
        panel.close()
        panel.edge(NSColor(0x272f42).withAlphaComponent(0.35), 2.4)
        panel.metal([0xffffff, 0xeff1f6, 0xdadfe9, 0xb7becd, 0xc7ceda, 0xeff1f5], .shelf)
        panel.edge(NSColor(0x404959), 0.85)
        line(171, 131.55, w - 1.5, 131.55, NSColor(0xffffff, .shelf), 1.1)
    }

    private func paintTransport() {
        for (i, id) in commands.enumerated() {
            let outer = i == 0 || i == 4
            let x = 19 + CGFloat(i) * 30
            let center = P(x: x + (i == 0 ? 0.7 : i == 4 ? -0.7 : 0), y: outer ? 140 : 141.5)
            let radius: CGFloat = outer ? 13 : 14.5
            let down = pressed == id
            let hot = hover == id
            let lit =
                (id == "play" && app.status == .playing) || (id == "pause" && app.status == .paused)
                || (id == "stop" && app.status == .stopped)
            let socket = R(center.x - radius, center.y - radius, radius * 2, radius * 2)
            NSGraphicsContext.saveGraphicsState()
            if outer, let cg = NSGraphicsContext.current?.cgContext {
                // The two end keys lean inward. Shear the sockets, keeping the
                // reflected strip horizontal and the double arrows upright.
                cg.translateBy(x: center.x, y: center.y)
                cg.concatenate(CGAffineTransform(a: 0.89, b: 0, c: i == 0 ? 0.26 : -0.26, d: 1, tx: 0, ty: 0))
                cg.translateBy(x: -center.x, y: -center.y)
            }
            Hardware.transport.draw(socket, down: down, hot: hot)
            NSGraphicsContext.restoreGraphicsState()
            transportGlyph(
                id, center: P(x: x + (i == 0 ? 0.5 : -0.5), y: (outer ? 140.5 : 141) + (down ? 0.65 : 0)),
                active: lit)
            hit(id, R(x - 15, 127, 30, 29))
        }
    }

    var seekTravel: ClosedRange<CGFloat> {
        if shaded { return (shadeDisplay.minX + 12)...max(shadeDisplay.minX + 13, shadeDisplay.maxX - 12) }
        return 25...(w - 112)
    }
    var seekFraction: CGFloat {
        app.duration > 0 ? (slider ?? min(1, max(0, app.elapsed / app.duration))) : 0
    }
    private func paintSeek() {
        let seek = R(7, 109, w - 101, 13)
        let x = seek.minX + seekFraction * (seek.width - 36)
        groove(seek.insetBy(dx: 1.25, dy: 2.65), fillTo: app.duration > 0 ? x + 18 : nil)
        if app.duration > 0 { thumb(R(x + 1, 110.4, 33, 10), down: pressed == "seek") }
        hit("seek", seek.insetBy(dx: 0, dy: -3))
    }

    func paintVolume() {
        let mute = shaded ? R(147, 7, 15, 15) : R(162.5, 137.5, 18, 18)
        metalKey(mute, down: pressed == "mute", hot: hover == "mute")
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: mute.midX, yBy: mute.midY + (pressed == "mute" ? 0.6 : 0))
        if shaded { transform.scale(by: 0.76) }
        transform.concat()
        speaker(.zero, muted: app.prefs.muted)
        NSGraphicsContext.restoreGraphicsState()
        hit("mute", shaded ? R(144, 5, 20, 19) : R(161, 134, 23, 23))
        let x: CGFloat = shaded ? 164 : 184
        let y: CGFloat = shaded ? 17.5 : 149.8
        let travel: CGFloat = shaded ? 40 : 66
        let width: CGFloat = shaded ? 16 : 17
        let center = x + width / 2 + CGFloat(app.prefs.volume) * travel / 100
        for i in 0..<7 {
            let d = CGFloat(i)
            let s = (shaded ? 0.5 : 1) * (3.3 + d * 0.93)
            let dx = x + (shaded ? 6.5 : 12.5) + d * (shaded ? 6.6 : 10.2)
            Hardware.dimple.draw(R(dx - s / 2, y - (shaded ? 5.2 : 5.9) - s, s, s))
        }
        let rail: CGFloat = shaded ? 5 : 6.8
        let cap: CGFloat = shaded ? 7 : 8.4
        groove(R(x + 0.8, y - rail / 2, travel + width - 1.6, rail), fillTo: center)
        thumb(R(center - width / 2, y - cap / 2, width, cap), down: pressed == "volume")
        hit("volume", shaded ? R(x, 5, travel + width, 19) : R(x, y - 16, travel + width, 24))
    }

    func flapKey(_ id: String, _ c: P, up: Bool) {
        metalKey(R(c.x - 13.3, c.y - 4.8, 26.6, 9.6), down: pressed == id, hot: hover == id)
        triangle(
            P(x: c.x, y: c.y + (pressed == id ? 0.65 : 0)), width: 3, height: 5.3,
            direction: P(x: 0, y: up ? -1 : 1), ink: .keyInk)
    }

    private func paintBolt() {
        let x = w - 29
        let y: CGFloat = pressed == "about" ? 138.85 : 138.1
        func point(_ u: CGFloat, _ v: CGFloat) -> P { P(x: x + u, y: y + v) }
        let bolt = polygon([
            point(13.6, 0), point(2.4, 6.65), point(2.4, 8.5), point(4.5, 8.5),
            point(0, 15.3), point(11.15, 8.6), point(11.15, 6.65), point(9.05, 6.65),
        ])
        bolt.metal(
            hover == "about" ? [0xfff870, 0xffad00, 0xffec50] : [0xffb800, 0xffed2b, 0xff8000], .bolt,
            angle: 53)
        polygon([point(13.6, 0), point(9.05, 6.65), point(2.4, 8.5)]).metal(
            [0xffde18, 0xff6600], .bolt, angle: 42)
        polygon([point(0, 15.3), point(11.15, 6.65), point(11.15, 8.6)]).paint(NSColor(0xf25000, .bolt))
        bolt.edge(NSColor(pressed == "about" ? 0x973000 : 0xdd3900, .bolt), 0.9)
        hit("about", R(w - 33, 136, 17, 18))
    }

    override func mouseDown(with event: NSEvent) {
        eqFocused = app.prefs.showEQ && !shaded && configTab == 0 && point(event).y >= 163
        super.mouseDown(with: event)
    }
    override func doubleTitle() { app.action("shade") }
    override func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        app.resizeMain(width: max(354, width) * app.prefs.scale)
    }
    override func scrollWheel(with event: NSEvent) {
        guard event.scrollingDeltaY != 0 else { return }
        if showingThemes && themes.contains(point(event), in: self) {
            themes.scroll(event)
            needsDisplay = true
            return
        }
        let id = target(point(event))
        if id.hasPrefix("band") || id == "balance" || id == "seek" {
            let control = SkinControl(id, view: self)
            if event.scrollingDeltaY > 0 {
                _ = control.accessibilityPerformIncrement()
            } else {
                _ = control.accessibilityPerformDecrement()
            }
        } else {
            app.changeVolume(app.prefs.volume + (event.scrollingDeltaY > 0 ? 2 : -2))
        }
    }
    override func started(_ p: P, _ event: NSEvent) {
        if showingThemes && themes.start(at: p, in: self) { return }
        super.started(p, event)
    }
    override func dragged(_ p: P, _ event: NSEvent) {
        switch pressed {
        case "thumb" where showingThemes: themes.drag(to: p, in: self)
        case "volume": app.changeVolume(Int((shaded ? (p.x - 172) / 0.40 : (p.x - 192.5) / 0.66).rounded()))
        case "seek":
            guard app.duration > 0 else { return }
            let travel = seekTravel
            slider = min(1, max(0, (p.x - travel.lowerBound) / (travel.upperBound - travel.lowerBound)))
            app.flash("Seek to " + clockText(slider! * app.duration))
        case "balance":
            let b = event.clickCount == 2 ? 0 : Double(p.x - balanceCenter) / 27
            app.prefs.balance = abs(b) < 0.09 ? 0 : min(1, max(-1, b))
            app.updateEQ()
            app.reportEQ("Balance: \(Int(app.prefs.balance*100))")
        default:
            if pressed.hasPrefix("band"), let i = Int(pressed.dropFirst(4)) {
                let gain = event.clickCount == 2 ? 0 : min(12, max(-12, (eqZero - p.y) * 12 / 29))
                app.prefs.gains[i] = (gain * 10).rounded() / 10
                app.updateEQ(saveGains: true)
                app.reportEQ(
                    (i == 0 ? "Preamp" : "\(Int(Deck.frequencies[i-1])) Hz")
                        + String(format: "  %+.1f dB", app.prefs.gains[i]))
            }
        }
    }
    override func mouseUp(with event: NSEvent) {
        if let slider {
            app.seek(slider * app.duration)
            self.slider = nil
        }
        super.mouseUp(with: event)
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if showingThemes && themes.click(id) { return }
        if id == "info" && event.clickCount < 2 { return }
        if id == "stop" && event.modifierFlags.contains(.shift) {
            app.fadeStop()
            return
        }
        if id == "previous" || id == "next" {
            if event.modifierFlags.contains(.shift) {
                app.action(id == "previous" ? "back" : "forward")
                return
            }
            if event.modifierFlags.contains(.control) {
                app.prepareTransport()
                app.playAt(id == "previous" ? 0 : app.prefs.queue.tracks.count - 1)
                return
            }
        }
        if id == "open" && event.modifierFlags.contains(.control) {
            app.action("url")
            return
        }
        if id == "open" && event.modifierFlags.contains(.shift) {
            app.action("folder")
            return
        }
        if id == "stop" && event.modifierFlags.contains(.control) {
            app.action("after")
            return
        }
        if id == "presets" {
            app.popup.open("Presets", in: self, at: point(event))
            return
        }
        if id.hasPrefix("tab") {
            configTab = Int(id.suffix(1)) ?? 0
            eqFocused = configTab == 0
            return
        }
        super.clicked(id, event)
    }
    override func rightMouseDown(with event: NSEvent) {
        let id = target(point(event))
        if id == "open" {
            app.action("url")
        } else if id == "visual" {
            app.popup.open("Visualization", in: self, at: point(event))
        } else {
            super.rightMouseDown(with: event)
        }
    }
}
