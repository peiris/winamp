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
    var commands: [(place: Int, id: String)] {
        SkinTheme.current.onePlayButton
            ? [(0, "previous"), (2, "playPause"), (4, "next")]
            : Array(["previous", "play", "pause", "stop", "next"].enumerated()).map { ($0.offset, $0.element) }
    }
    var bodyHeight: CGFloat { shaded ? 30 : app.prefs.showEQ ? 336 : 197 }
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
        let casePath = rounded(R(0.45, 0.45, w - 0.9, 192.1), corner(8.9))
        let art = SkinTheme.current.paint("player", in: R(0, 0, w, 194.5), colors: [.body]) != .none
        casePath.clipped {
            if !art {
                caseMetal(R(0, 33.5, w, 159.5), controlHeight: 49, transport: true)
                paintShelf()
                Hardware.casing.draw(R(0, 25, w, 168.5), radius: corner(9.25))
            }
            paintDisplay()
            paintTransport()
            paintSeek()
            paintSideControls()
            paintVolume()
            paintLinks()
            paintBolt()
            if !art { grip(R(w - 21.5, 171.5, 20.5, 20.5)) }
            hit("resize", R(w - 21.5, 171.5, 21.5, 21.5))
        }
        if !art { casePath.edge(NSColor(0x111725), 0.95) }
        titlebar("WINAMP", "quit", controls: true)
        menubar(["File", "Play", "Options", "View", "Help"])
        SkinType.micro("VIDEO/VIS", in: R(w - 50, 29, 44, 8), ink: .menuInk, as: "video")
        if SkinTheme.current.paint("flap", "video", in: R(w - 50.5, 41, 44.5, 18), colors: [.body]) == .none {
            let flap = rounded(R(w - 50.5, 32.5, 44.5, 26.5), 9.5)
            NSBezierPath(rect: R(w - 51.5, 40.7, 47, 20.5)).clipped {
                flap.metal([0xffffff, 0xf5f6fa, 0xc4cad6])
                flap.edge(NSColor(0x242a36), 0.9)
            }
        }
        flapKey("video", P(x: w - 28.0, y: 50.0), up: app.video.isVisible)
        hit("video", R(w - 54, 23, 51.5, 37))
        SkinType.micro(
            "CONFIG", in: R(w - 96, 168, 49, 8),
            ink: NSColor(0, .config).legible(on: NSColor(0xdadfe9, .shelf)), as: "config")
        if !app.prefs.showEQ {
            let socket = R(w - 93.5, 179.75, 44.5, 15.0)
            if SkinTheme.current.paint("flap", "config", in: socket, colors: [.body]) == .none {
                let tab = rounded(socket, 7)
                tab.metal([0x697385, 0xe3e7ef, 0xc4cad6])
                tab.edge(NSColor(0x161c28), 0.85)
            }
            flapKey("config", P(x: w - 71.5, y: 187), up: false)
        }
        hit("config", R(w - 96, 165.5, 48, 29))
    }

    private func paintShelf() {
        let frame = R(162, 156.5, w - 162, 38.0)
        guard SkinTheme.current.paint("shelf", in: frame, colors: [.shelf, .config]) == .none else { return }
        let panel = NSBezierPath()
        panel.move(to: P(x: 162, y: 194.5))
        panel.curve(
            to: P(x: 205, y: 156.5), controlPoint1: P(x: 194.5, y: 193), controlPoint2: P(x: 179, y: 156.5))
        panel.line(to: P(x: w, y: 156.5))
        panel.line(to: P(x: w, y: 194.5))
        panel.close()
        panel.edge(NSColor(0x272f42).withAlphaComponent(0.35), 2.9)
        panel.metal([0xffffff, 0xeff1f6, 0xdadfe9, 0xb7becd, 0xc7ceda, 0xeff1f5], .shelf)
        panel.edge(NSColor(0x404959), 0.85)
        line(205, 157.85, w - 2.0, 157.85, NSColor(0xffffff, .shelf), 1.3)
    }

    private func paintTransport() {
        for (i, id) in commands {
            let outer = i == 0 || i == 4
            let x = 23 + CGFloat(i) * 36
            let center = P(x: x + (i == 0 ? 0.7 : i == 4 ? -0.7 : 0), y: outer ? 168 : 170.0)
            let radius: CGFloat = outer ? 15.5 : 17.5
            let down = pressed == id
            let hot = hover == id
            let lit = isOn(id)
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
                    id, center: P(x: x + (i == 0 ? 0.5 : -0.5), y: (outer ? 168.5 : 169) + (down ? 0.65 : 0)),
                    active: lit, down: down, hot: hot)
            }
            hit(id, R(x - 18, 152.5, 36, 35))
        }
    }

    var seekTravel: ClosedRange<CGFloat> {
        if shaded { return (shadeDisplay.minX + 14.5)...max(shadeDisplay.minX + 15.5, shadeDisplay.maxX - 14.5) }
        return 30...(w - 134.5)
    }
    var seekFraction: CGFloat {
        app.duration > 0 ? (slider ?? min(1, max(0, app.elapsed / app.duration))) : 0
    }
    private func paintSeek() {
        let seek = R(8.5, 131, w - 121, 15.5)
        let x = seek.minX + seekFraction * (seek.width - 43)
        groove(seek.insetBy(dx: 1.5, dy: 3.2), "seek", fillTo: app.duration > 0 ? x + 21.5 : nil)
        if app.duration > 0 { thumb(R(x + 1, 132.5, 39.5, 12), "seek", down: pressed == "seek") }
        hit("seek", seek.insetBy(dx: 0, dy: -3.5))
    }

    func paintVolume() {
        let mute = shaded ? R(176.5, 8.5, 18, 18) : R(195.0, 165.0, 21.5, 21.5)
        let art = metalKey(
            mute, "mute", down: pressed == "mute", on: app.prefs.muted, hot: hover == "mute")
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: mute.midX, yBy: mute.midY + (pressed == "mute" ? 0.6 : 0))
        if shaded { transform.scale(by: 0.76) }
        transform.concat()
        if art != .own {
            speaker(.zero, muted: app.prefs.muted, down: pressed == "mute", hot: hover == "mute")
        }
        NSGraphicsContext.restoreGraphicsState()
        hit("mute", shaded ? R(173, 6, 24, 23) : R(193, 161, 27.5, 27.5))
        let x: CGFloat = shaded ? 197 : 221
        let y: CGFloat = shaded ? 21.0 : 179.75
        let travel: CGFloat = shaded ? 48 : 79
        let width: CGFloat = shaded ? 19 : 20.5
        let center = x + width / 2 + CGFloat(app.prefs.volume) * travel / 100
        for i in 0..<7 {
            let d = CGFloat(i)
            let s = (shaded ? 0.5 : 1) * (3.95 + d * 1.1)
            let dx = x + (shaded ? 8.0 : 15.0) + d * (shaded ? 7.9 : 12.25)
            Hardware.dimple.draw(R(dx - s / 2, y - (shaded ? 6.25 : 7.1) - s, s, s))
        }
        let rail: CGFloat = shaded ? 6 : 8.15
        let cap: CGFloat = shaded ? 8.5 : 10.1
        groove(R(x + 0.8, y - rail / 2, travel + width - 1.9, rail), "volume", fillTo: center)
        thumb(R(center - width / 2, y - cap / 2, width, cap), "volume", down: pressed == "volume")
        hit("volume", shaded ? R(x, 6, travel + width, 23) : R(x, y - 19, travel + width, 29))
    }

    func flapKey(_ id: String, _ c: P, up: Bool) {
        let art = metalKey(
            R(c.x - 15.95, c.y - 5.75, 31.9, 11.5), id, down: pressed == id, on: up, hot: hover == id)
        guard art != .own else { return }
        let center = P(x: c.x, y: c.y + (pressed == id ? 0.65 : 0))
        icon(id, center, 9, down: pressed == id, on: up, hot: hover == id) {
            triangle(center, width: 3.5, height: 6.35, direction: P(x: 0, y: up ? -1 : 1), ink: .keyInk)
        }
    }

    private func paintBolt() {
        let x = w - 34.8
        let y: CGFloat = pressed == "about" ? 166.6 : 165.7
        hit("about", R(w - 39.6, 163.2, 20.4, 21.6))
        let art = SkinTheme.current.paint(
            "logo", in: R(x - 1.2, 164.9, 18.7, 20.05), down: pressed == "about", hot: hover == "about",
            colors: [.bolt])
        guard SkinTheme.current.keepsStandard(art, "logo") else { return }
        func point(_ u: CGFloat, _ v: CGFloat) -> P { P(x: x + u, y: y + v) }
        let bolt = polygon([
            point(16.3, 0), point(2.9, 8.0), point(2.9, 10.2), point(5.4, 10.2),
            point(0, 18.35), point(13.4, 10.3), point(13.4, 8.0), point(10.85, 8.0),
        ])
        bolt.metal(
            hover == "about" ? [0xfff870, 0xffad00, 0xffec50] : [0xffb800, 0xffed2b, 0xff8000], .bolt,
            angle: 53)
        polygon([point(16.3, 0), point(10.85, 8.0), point(2.9, 10.2)]).metal(
            [0xffde18, 0xff6600], .bolt, angle: 42)
        polygon([point(0, 18.35), point(13.4, 8.0), point(13.4, 10.3)]).paint(NSColor(0xf25000, .bolt))
        bolt.edge(NSColor(pressed == "about" ? 0x973000 : 0xdd3900, .bolt), 0.9)
    }

    override func mouseDown(with event: NSEvent) {
        eqFocused =
            skinLayout == nil
            ? app.prefs.showEQ && !shaded && configTab == 0 && point(event).y >= 196
            : target(point(event)).hasPrefix("band")
        super.mouseDown(with: event)
    }
    override func doubleTitle() { app.action("shade") }
    override func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        app.resizeMain(width: max(App.startWidth, width) * app.prefs.scale)
    }
    override func scrollWheel(with event: NSEvent) {
        if touch("wheel", target(point(event)), event) { return }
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
        case "volume": app.changeVolume(Int((shaded ? (p.x - 206.5) / 0.48 : (p.x - 231.25) / 0.79).rounded()))
        case "seek":
            guard app.duration > 0 else { return }
            let travel = seekTravel
            slider = min(1, max(0, (p.x - travel.lowerBound) / (travel.upperBound - travel.lowerBound)))
            app.flash("Seek to " + clockText(slider! * app.duration))
        case "balance":
            setBalance(event.clickCount == 2 ? 0 : Double(p.x - balanceCenter) / 32.5)
        default:
            if pressed.hasPrefix("band"), let i = Int(pressed.dropFirst(4)) {
                setGain(i, event.clickCount == 2 ? 0 : (eqZero - p.y) * 12 / 35)
            }
        }
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if showingThemes && themes.click(id) { return }
        if id == "info" {
            super.clicked(id, event)
            return
        }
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
