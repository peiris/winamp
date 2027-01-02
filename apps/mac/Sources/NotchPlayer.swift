import AppKit

// A small player around the notch. Without one it hangs from the top center of the screen. It opens under the pointer.
final class NotchPlayer: NSObject {
    private final class Panel: NSPanel {
        // AppKit would push it down below the menu bar.
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }
    struct Place: Equatable {
        var screen: R
        var gap: CGFloat
        var height: CGFloat
        var hasNotch: Bool

        init(screen: R, notch: R?, menuBar: CGFloat) {
            self.screen = notch.map { R($0.midX - screen.width / 2, screen.minY, screen.width, screen.height) } ?? screen
            gap = notch?.width ?? 150
            height = notch?.height ?? max(24, menuBar)
            hasNotch = notch != nil
        }
        static var current: Place? {
            let screens = NSScreen.screens
            for screen in screens {
                guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
                    screen.safeAreaInsets.top > 0, left.width + right.width < screen.frame.width
                else { continue }
                let height = screen.safeAreaInsets.top
                let notch = R(
                    screen.frame.minX + left.width, screen.frame.maxY - height,
                    screen.frame.width - left.width - right.width, height)
                return Place(screen: screen.frame, notch: notch, menuBar: height)
            }
            guard let screen = app.main.screen ?? screens.first else { return nil }
            return Place(screen: screen.frame, notch: nil, menuBar: screen.frame.maxY - screen.visibleFrame.maxY)
        }
        // The curves where the shape meets the top of the screen are outside its body.
        static let flare: CGFloat = 6
        var closed: NSSize { NSSize(width: gap + 2 * (height + 6 + Self.flare), height: height) }
        var open: NSSize { NSSize(width: max(400, closed.width + 40), height: height + 142) }
        func frame(_ size: NSSize) -> R {
            R((screen.midX - size.width / 2).rounded(), screen.maxY - size.height, size.width, size.height)
        }
    }

    final class Card: Surface {
        var place = Place(screen: .zero, notch: nil, menuBar: 24)
        var progress: CGFloat = 0
        private var bar = R.zero
        override var clipRadius: CGFloat { 0 }

        var shapeSize: NSSize {
            let (from, to) = (place.closed, place.open)
            return NSSize(
                width: from.width + (to.width - from.width) * progress,
                height: from.height + (to.height - from.height) * progress)
        }
        private func outline(_ size: NSSize) -> NSBezierPath {
            let flare = Place.flare
            let round = 10 + 14 * progress
            let (left, right) = ((w - size.width) / 2, (w + size.width) / 2)
            let low = size.height
            let path = NSBezierPath()
            path.move(to: P(x: left, y: 0))
            path.curve(to: P(x: left + flare, y: flare), controlPoint1: P(x: left + flare, y: 0), controlPoint2: P(x: left + flare, y: 0))
            path.line(to: P(x: left + flare, y: low - round))
            path.curve(
                to: P(x: left + flare + round, y: low), controlPoint1: P(x: left + flare, y: low - round * 0.4),
                controlPoint2: P(x: left + flare + round * 0.4, y: low))
            path.line(to: P(x: right - flare - round, y: low))
            path.curve(
                to: P(x: right - flare, y: low - round), controlPoint1: P(x: right - flare - round * 0.4, y: low),
                controlPoint2: P(x: right - flare, y: low - round * 0.4))
            path.line(to: P(x: right - flare, y: flare))
            path.curve(to: P(x: right, y: 0), controlPoint1: P(x: right - flare, y: 0), controlPoint2: P(x: right - flare, y: 0))
            path.close()
            return path
        }
        private var accent: NSColor {
            let color = NSColor(0x4488e0, .active)
            return color.luminance < 0.12 ? .white : color
        }
        private func words(_ text: String, _ r: R, _ size: CGFloat, _ alpha: CGFloat, bold: Bool = false, center: Bool = false) {
            label(
                text, r, size, .white.withAlphaComponent(alpha), center: center,
                menuFont: .monospacedDigitSystemFont(ofSize: size, weight: bold ? .semibold : .regular))
        }
        private func cover(_ track: Track, _ r: R) {
            rounded(r, r.width * 0.18).clipped { paintArt(track, r) }
        }
        private func faded(_ alpha: CGFloat, _ draw: () -> Void) {
            guard alpha > 0, let context = NSGraphicsContext.current?.cgContext else { return }
            context.saveGState()
            context.setAlpha(min(1, alpha))
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            draw()
            context.endTransparencyLayer()
            context.restoreGState()
        }
        var names: (title: String, artist: String, album: String) {
            app.current.map(app.mediaKeys.labels) ?? ("", "", "")
        }
        override func paint() {
            guard let track = app.current else { return }
            let size = shapeSize
            let shape = outline(size)
            shape.paint(.black)
            hit("showPlayer", R((w - size.width) / 2, 0, size.width, size.height))
            shape.clipped {
                faded(1 - progress * 3) { paintClosed(track, size) }
                faded((progress - 0.4) / 0.6) { paintOpen(track) }
            }
        }
        private func paintClosed(_ track: Track, _ size: NSSize) {
            let side = place.height - 10
            let left = (w - size.width) / 2 + Place.flare + 8
            cover(track, R(left, 5, side, side))
            let area = R((w + size.width) / 2 - Place.flare - 8 - side, 7, side, place.height - 14)
            let bars = 5, step = area.width / 5
            for i in 0..<bars {
                let level = app.status == .playing ? app.spectrum.levels[i * 3..<i * 3 + 4].max() ?? 0 : 0
                let height = max(3, area.height * CGFloat(min(1, level)))
                rounded(R(area.minX + CGFloat(i) * step, area.midY - height / 2, step - 1.5, height), 1.2).paint(accent)
            }
            if !place.hasNotch {
                words(names.title, R(left + side + 8, 0, area.minX - left - side - 16, place.height), 11.5, 1, center: true)
            }
        }
        private func paintOpen(_ track: Track) {
            let left: CGFloat = 26, top = place.height + 6
            cover(track, R(left, top, 56, 56))
            let text = R(left + 68, top, w - 2 * left - 68, 20)
            let (title, artist, album) = names
            let line = app.lyrics.line()
            words(title, text, 14, 1, bold: true)
            words(artist.isEmpty ? album : artist, text.offsetBy(dx: 0, dy: 19), 12.5, 0.75)
            if !line.isEmpty {
                label(
                    line, text.offsetBy(dx: 0, dy: 37), 12, accent, menuFont: .systemFont(ofSize: 12, weight: .medium))
            } else if !artist.isEmpty {
                words(album, text.offsetBy(dx: 0, dy: 37), 12, 0.5)
            }

            let row = top + 66
            if app.duration > 0 {
                let share = CGFloat(app.player.slider ?? min(1, max(0, app.elapsed / app.duration)))
                let long = app.duration >= 3600
                let room: CGFloat = long ? 50 : 36
                bar = R(left + room, row + 6, w - 2 * (left + room), 4)
                rounded(bar, 2).paint(.white.withAlphaComponent(0.25))
                rounded(R(bar.minX, bar.minY, max(4, bar.width * share), 4), 2).paint(accent)
                if hover == "seek" || pressed == "seek" {
                    let x = bar.minX + bar.width * share
                    NSBezierPath(ovalIn: R(x - 5, bar.midY - 5, 10, 10)).paint(.white)
                }
                let now = app.duration * Double(share)
                words(trackTime(now), R(left, row, room, 16), 10.5, 0.65)
                words("-" + trackTime(floor(app.duration) - floor(now)), R(bar.maxX + 6, row, room, 16), 10.5, 0.65)
                if progress == 1 { hit("seek", bar.insetBy(dx: -4, dy: -7)) }
            } else {
                words(app.status == .loading ? "Loading…" : "Live", R(left, row, w - 2 * left, 16), 10.5, 0.65, center: true)
            }

            let center = P(x: w / 2, y: row + 41)
            for (id, x) in [("previous", -54.0), ("playPause", 0), ("next", 54)] {
                let middle = P(x: center.x + x, y: center.y)
                let socket = R(middle.x - 19, middle.y - 19, 38, 38)
                if progress == 1 { hit(id, socket) }
                if hover == id || pressed == id {
                    NSBezierPath(ovalIn: socket).paint(.white.withAlphaComponent(pressed == id ? 0.28 : 0.14))
                }
                glyph(id, middle)
            }
        }
        private func glyph(_ id: String, _ c: P) {
            if id == "playPause" {
                if app.status == .playing || app.status == .loading {
                    for x in [-7.0, 2] { rounded(R(c.x + x, c.y - 9, 5, 18), 1.5).paint(.white) }
                } else {
                    triangle(P(x: c.x + 1.5, y: c.y), width: 16, height: 19, direction: P(x: 1, y: 0), ink: .white)
                }
                return
            }
            let way: CGFloat = id == "next" ? 1 : -1
            for x in [-5.0, 4] {
                triangle(P(x: c.x + way * x, y: c.y), width: 9, height: 13, direction: P(x: way, y: 0), ink: .white)
            }
        }

        override func mouseDown(with event: NSEvent) {
            // Everything that isn't a control would otherwise start moving the window.
            if target(point(event)).isEmpty { return }
            super.mouseDown(with: event)
        }
        override func started(_ p: P, _ event: NSEvent) { dragged(p, event) }
        override func dragged(_ p: P, _ event: NSEvent) {
            guard pressed == "seek", bar.width > 0 else { return }
            app.player.slider = Double(min(1, max(0, (p.x - bar.minX) / bar.width)))
        }
        override func clicked(_ id: String, _ event: NSEvent) {
            switch id {
            case "previous", "playPause", "next": app.action(id)
            case "showPlayer":
                NSApp.activate(ignoringOtherApps: true)
                if app.main.isMiniaturized { app.main.deminiaturize(nil) }
                app.main.makeKeyAndOrderFront(nil)
            default: break
            }
        }
        override func rightMouseDown(with event: NSEvent) {}
    }

    let card = Card(frame: .zero)
    private(set) var isOpen = false
    private var place: Place?
    private var link: CADisplayLink?
    private var moved = 0.0
    private var turn: Date?
    private var drawn = Date.distantPast
    private var shown: [String] = []
    private lazy var panel: NSPanel = {
        let panel = Panel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        // Hiding Winamp puts its windows away, which is when these controls are needed most.
        panel.canHide = false
        panel.acceptsMouseMovedEvents = true
        // Not over the full-screen windows of other apps, where it would cover a film.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        card.wantsLayer = true
        card.layerContentsRedrawPolicy = .duringViewResize
        panel.contentView = card
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        return panel
    }()
    var isVisible: Bool { place != nil }

    @objc private func screensChanged() { if isVisible { hide() } }

    // Called on every tick of the player.
    func update() {
        guard app.prefs.notch == true, app.current != nil, app.status != .stopped, app.fullscreen == nil else {
            if isVisible { hide() }
            return
        }
        if !isVisible {
            guard let place = Place.current else { return }
            show(at: place)
        }
        follow(NSEvent.mouseLocation)
        let names = card.names
        // While a song plays, the time is drawn on a schedule of its own.
        let time = app.status == .playing ? "" : "\(app.elapsed) \(app.duration)"
        let state = [
            names.title, names.artist, names.album, "\(app.status)", time, app.lyrics.line(), SkinTheme.current.id.uuidString,
        ]
        let isDue = app.status == .playing && -drawn.timeIntervalSinceNow > 0.045
        if state != shown || isDue {
            shown = state
            drawn = Date()
            card.needsDisplay = true
        }
    }
    func show(at place: Place) {
        self.place = place
        card.place = place
        card.progress = 0
        isOpen = false
        resize(to: place.closed)
        panel.orderFrontRegardless()
    }
    func hide() {
        stopMoving()
        place = nil
        isOpen = false
        turn = nil
        shown = []
        if card.pressed == "seek" { app.player.slider = nil }
        (card.pressed, card.hover) = ("", "")
        panel.orderOut(nil)
    }
    // Waits a moment, so that a pointer on its way to the menu bar doesn't open it.
    private func follow(_ pointer: P) {
        guard let place else { return }
        var area = place.frame(card.shapeSize)
        area.size.height += 2
        let wanted = area.contains(pointer) || !card.pressed.isEmpty
        guard wanted != isOpen else {
            turn = nil
            return
        }
        let since = turn ?? Date()
        turn = since
        if -since.timeIntervalSinceNow >= (wanted ? 0.12 : 0.25) { open(wanted) }
    }
    func open(_ wanted: Bool, animated: Bool = true) {
        guard let place, wanted != isOpen else { return }
        isOpen = wanted
        turn = nil
        if wanted { resize(to: place.open) }
        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            guard link == nil else { return }
            moved = CACurrentMediaTime()
            link = card.displayLink(target: self, selector: #selector(step))
            link?.add(to: .main, forMode: .common)
        } else {
            settle()
        }
    }
    private var travel: CGFloat = 0
    @objc private func step() {
        let now = CACurrentMediaTime()
        let change = CGFloat(min(0.05, now - moved) / 0.26)
        moved = now
        travel = min(1, max(0, travel + (isOpen ? change : -change)))
        card.progress = travel * travel * (3 - 2 * travel)
        card.needsDisplay = true
        if travel == (isOpen ? 1 : 0) { settle() }
    }
    private func settle() {
        link?.invalidate()
        link = nil
        travel = isOpen ? 1 : 0
        card.progress = travel
        card.needsDisplay = true
        if let place, !isOpen {
            card.hover = ""
            resize(to: place.closed)
        }
    }
    private func resize(to size: NSSize) {
        guard let place else { return }
        panel.setFrame(place.frame(size), display: false)
        card.needsDisplay = true
        card.displayIfNeeded()
    }
    private func stopMoving() {
        link?.invalidate()
        link = nil
        travel = 0
        card.progress = 0
    }
}
