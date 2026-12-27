import AppKit

final class PlayerView: Surface {
    var shaded = false
    let themes = ThemeList()
    var configTab = 0 {
        didSet { if configTab == 2 { themes.select(app.prefs.theme) } }
    }
    var showingThemes: Bool { app.prefs.showEQ && !shaded && skinLayout == nil && configTab == 2 }
    var eqFocused = false
    var slider: Double?
    var queueOffset = 0
    var queueCurrent = -1
    var queueGrab: CGFloat = 0
    let commands = ["previous", "play", "pause", "stop", "next"]
    var bodyHeight: CGFloat { shaded ? 25 : app.prefs.showEQ ? 280 : 164 }
    override var skinWindow: SkinWindow? { shaded ? .windowshade : .player }
    var canOpenDrawer: Bool { shaded || skinPlan == nil || (skinPlan?.drawer ?? 0) > 0 }
    override var drawerOpen: Bool {
        !shaded && app.prefs.showEQ && (SkinTheme.current.layouts[.player]?.drawer ?? 0) > 0
    }

    override func paint() {
        if shaded {
            paintShade()
            return
        }
        if app.prefs.showEQ { paintConfig() }
        let casePath = rounded(R(0.45, 0.45, w - 0.9, 160.1), corner(7.4))
        let art = SkinTheme.current.paint("player", in: R(0, 0, w, 162), colors: [.body]) != .none
        casePath.clipped {
            if !art {
                caseMetal(R(0, 28, w, 133), controlHeight: 41, transport: true)
                paintShelf()
                Hardware.casing.draw(R(0, 21, w, 140.5), radius: corner(7.7))
            }
            paintDisplay()
            paintTransport()
            paintSeek()
            paintSideControls()
            paintVolume()
            paintLinks()
            paintBolt()
            if !art { grip(R(w - 18, 143, 17, 17)) }
            hit("resize", R(w - 18, 143, 18, 18))
        }
        if !art { casePath.edge(NSColor(0x111725), 0.95) }
        titlebar("WINAMP", "quit", controls: true)
        menubar(["File", "Play", "Options", "View", "Help"])
        SkinType.micro("VIDEO/VIS", in: R(w - 41, 24, 35, 7), ink: .menuInk)
        if SkinTheme.current.paint("flap", "video", in: R(w - 42, 34, 37, 15), colors: [.body]) == .none {
            let flap = rounded(R(w - 42, 27, 37, 22), 8)
            NSBezierPath(rect: R(w - 43, 33.9, 39, 17)).clipped {
                flap.metal([0xffffff, 0xf5f6fa, 0xc4cad6])
                flap.edge(NSColor(0x242a36), 0.9)
            }
        }
        flapKey("video", P(x: w - 23.5, y: 41.5), up: app.video.isVisible)
        hit("video", R(w - 45, 19, 43, 31))
        SkinType.micro(
            "CONFIG", in: R(w - 80, 140, 41, 7),
            ink: NSColor(0, .config).legible(on: NSColor(0xdadfe9, .shelf)))
        if !app.prefs.showEQ {
            let socket = R(w - 78, 149.8, 37, 12.5)
            if SkinTheme.current.paint("flap", "config", in: socket, colors: [.body]) == .none {
                let tab = rounded(socket, 6)
                tab.metal([0x697385, 0xe3e7ef, 0xc4cad6])
                tab.edge(NSColor(0x161c28), 0.85)
            }
            flapKey("config", P(x: w - 59.5, y: 156), up: false)
        }
        hit("config", R(w - 80, 138, 40, 24))
    }

    private func paintShelf() {
        let frame = R(135, 130.5, w - 135, 31.5)
        guard SkinTheme.current.paint("shelf", in: frame, colors: [.shelf, .config]) == .none else { return }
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
            let own = SkinTheme.current.hasArt(for: "transport." + id)
            if outer, !own, let cg = NSGraphicsContext.current?.cgContext {
                // The two end keys lean inward. Shear the sockets, keeping the
                // reflected strip horizontal and the double arrows upright.
                cg.translateBy(x: center.x, y: center.y)
                cg.concatenate(CGAffineTransform(a: 0.89, b: 0, c: i == 0 ? 0.26 : -0.26, d: 1, tx: 0, ty: 0))
                cg.translateBy(x: -center.x, y: -center.y)
            }
            let art = Hardware.transport.draw(socket, id, down: down, on: lit, hot: hot)
            NSGraphicsContext.restoreGraphicsState()
            if art != .own {
                transportGlyph(
                    id, center: P(x: x + (i == 0 ? 0.5 : -0.5), y: (outer ? 140.5 : 141) + (down ? 0.65 : 0)),
                    active: lit)
            }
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
        groove(seek.insetBy(dx: 1.25, dy: 2.65), "seek", fillTo: app.duration > 0 ? x + 18 : nil)
        if app.duration > 0 { thumb(R(x + 1, 110.4, 33, 10), "seek", down: pressed == "seek") }
        hit("seek", seek.insetBy(dx: 0, dy: -3))
    }

    func paintVolume() {
        let mute = shaded ? R(147, 7, 15, 15) : R(162.5, 137.5, 18, 18)
        let art = metalKey(
            mute, "mute", down: pressed == "mute", on: app.prefs.muted, hot: hover == "mute")
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: mute.midX, yBy: mute.midY + (pressed == "mute" ? 0.6 : 0))
        if shaded { transform.scale(by: 0.76) }
        transform.concat()
        if art != .own { speaker(.zero, muted: app.prefs.muted) }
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
        groove(R(x + 0.8, y - rail / 2, travel + width - 1.6, rail), "volume", fillTo: center)
        thumb(R(center - width / 2, y - cap / 2, width, cap), "volume", down: pressed == "volume")
        hit("volume", shaded ? R(x, 5, travel + width, 19) : R(x, y - 16, travel + width, 24))
    }

    func flapKey(_ id: String, _ c: P, up: Bool) {
        let art = metalKey(
            R(c.x - 13.3, c.y - 4.8, 26.6, 9.6), id, down: pressed == id, on: up, hot: hover == id)
        guard art != .own else { return }
        triangle(
            P(x: c.x, y: c.y + (pressed == id ? 0.65 : 0)), width: 3, height: 5.3,
            direction: P(x: 0, y: up ? -1 : 1), ink: .keyInk)
    }

    private func paintBolt() {
        let x = w - 29
        let y: CGFloat = pressed == "about" ? 138.85 : 138.1
        hit("about", R(w - 33, 136, 17, 18))
        let art = SkinTheme.current.paint(
            "logo", in: R(x - 1, 137.4, 15.6, 16.7), down: pressed == "about", hot: hover == "about",
            colors: [.bolt])
        guard art == .none else { return }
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
    }

    override func mouseDown(with event: NSEvent) {
        eqFocused =
            skinLayout == nil
            ? app.prefs.showEQ && !shaded && configTab == 0 && point(event).y >= 163
            : target(point(event)).hasPrefix("band")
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
        if let bar = queueBar, skinLayout?.part("list")?.frame.contains(point(event)) == true {
            let steps = event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? 8 : 1)
            scrollQueue(to: bar.position - steps.rounded(.awayFromZero))
            return
        }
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
        if let bar = queueBar {
            if pressed == "thumb" { queueGrab = p.y - bar.thumb.minY }
            if pressed == "scroll" { scrollQueue(to: bar.pageTarget(at: p.y)) }
            if pressed.hasPrefix("queue:"), let i = Int(pressed.dropFirst(6)) {
                app.playlist.selected = IndexSet(integer: i)
                app.playlist.needsDisplay = true
            }
        }
        super.started(p, event)
    }
    func setBalance(_ value: Double) {
        app.prefs.balance = abs(value) < 0.09 ? 0 : min(1, max(-1, value))
        app.updateEQ()
        app.reportEQ("Balance: \(Int(app.prefs.balance*100))")
    }
    func setGain(_ i: Int, _ value: Double) {
        app.prefs.gains[i] = (min(12, max(-12, value)) * 10).rounded() / 10
        app.updateEQ(saveGains: true)
        app.reportEQ(
            (i == 0 ? "Preamp" : "\(Int(Deck.frequencies[i-1])) Hz")
                + String(format: "  %+.1f dB", app.prefs.gains[i]))
    }
    override func dragged(_ p: P, _ event: NSEvent) {
        if skinLayout != nil {
            if pressed == "thumb", let bar = queueBar {
                scrollQueue(to: bar.dragTarget(at: p.y, grab: queueGrab))
            }
            return
        }
        switch pressed {
        case "thumb" where showingThemes: themes.drag(to: p, in: self)
        case "volume": app.changeVolume(Int((shaded ? (p.x - 172) / 0.40 : (p.x - 192.5) / 0.66).rounded()))
        case "seek":
            guard app.duration > 0 else { return }
            let travel = seekTravel
            slider = min(1, max(0, (p.x - travel.lowerBound) / (travel.upperBound - travel.lowerBound)))
            app.flash("Seek to " + clockText(slider! * app.duration))
        case "balance":
            setBalance(event.clickCount == 2 ? 0 : Double(p.x - balanceCenter) / 27)
        default:
            if pressed.hasPrefix("band"), let i = Int(pressed.dropFirst(4)) {
                setGain(i, event.clickCount == 2 ? 0 : (eqZero - p.y) * 12 / 29)
            }
        }
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if showingThemes && themes.click(id) { return }
        if id == "info" && event.clickCount < 2 { return }
        if let bar = queueBar {
            if id == "up" || id == "down" {
                scrollQueue(to: bar.position + (id == "down" ? 1 : -1))
                return
            }
            if id.hasPrefix("queue:"), let i = Int(id.dropFirst(6)) {
                if event.clickCount == 2 {
                    app.prepareTransport()
                    app.playAt(i)
                }
                return
            }
            if id == "thumb" || id == "scroll" { return }
        }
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
