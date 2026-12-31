import AppKit

typealias R = NSRect
typealias P = NSPoint
extension NSRect {
    init(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        self.init(x: x, y: y, width: w, height: h)
    }
}

extension NSColor {
    convenience init(_ source: Int, _ part: SkinPart = .body, theme: SkinTheme = .current) {
        self.init(srgb: theme.rgb(source, part))
    }
    convenience init(srgb rgb: Int) {
        self.init(
            srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
func fill(_ rect: R, _ color: NSColor) {
    color.setFill()
    rect.fill()
}
func gradient(_ rect: R, _ first: Int, _ last: Int, _ part: SkinPart = .body) {
    NSGradient(starting: NSColor(first, part), ending: NSColor(last, part))?.draw(in: rect, angle: 90)
}
func outline(_ rect: R, _ color: NSColor) {
    color.setStroke()
    let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
    path.lineWidth = 1
    path.stroke()
}
func label(
    _ text: String, _ rect: R, _ size: CGFloat = 11, _ color: NSColor = .black, center: Bool = false,
    bold: Bool = false, menuFont: NSFont? = nil, role: SkinFontRole = .text, as name: String? = nil,
    on: Bool = false
) {
    if let name {
        caption(name, text, in: rect, on: on, ink: color, size: size, center: center) {
            label(text, rect, size, color, center: center, bold: bold, menuFont: menuFont, role: role)
        }
        return
    }
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    style.alignment = center ? .center : .left
    let font =
        menuFont ?? SkinTheme.current.font(role, size) ?? NSFont(
            name: bold ? "Arial-BoldMT" : "ArialMT", size: size)
        ?? NSFont.systemFont(ofSize: size)
    let str = NSAttributedString(
        string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    let shift = max(0, floor((rect.height - str.size().height) / 2))
    if SkinPreview.isRequested {
        let width = min(rect.width, str.size().width)
        let x = center ? rect.midX - width / 2 : rect.minX
        SkinPreview.read(text, R(x, rect.minY + shift, width, min(rect.height, str.size().height)), color)
    }
    str.draw(in: R(rect.minX, rect.minY + shift, rect.width, rect.height - shift))
}

final class AmpWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    // AppKit pushes a window out from under the menu bar, which splits a group crossing between displays.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    init(_ title: String, _ size: NSSize) {
        super.init(
            contentRect: R(origin: .zero, size: size), styleMask: [.borderless, .miniaturizable],
            backing: .buffered, defer: false)
        self.title = title
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        acceptsMouseMovedEvents = true
        isMovableByWindowBackground = false
        isRestorable = false
    }
    var top: P { P(x: frame.minX, y: frame.maxY) }
    var preferredSize: NSSize?
    private(set) var zoomFactor: CGFloat = 1
    private var canvas: NSSize?
    var logicalSize: NSSize { canvas ?? frame.size }

    // The size to return to when a skin's own layout is no longer in use.
    var standardSize: NSSize?
    private var layoutKey: String?
    private var surface: Surface? { contentView as? Surface }
    var margins: NSEdgeInsets { surface?.skinMargins ?? NSEdgeInsets() }

    // The skin, subviews, event conversion and accessibility frames share one coordinate system.
    func resize(_ wanted: NSSize) {
        var size = wanted
        if let view = surface, let layout = view.skinPlan {
            size = layout.clamp(wanted, open: view.drawerOpen)
            if layoutKey == view.skinKey, layout.wide || layout.tall {
                app.prefs.skinSizes = (app.prefs.skinSizes ?? [:]).merging(
                    [view.skinKey: NSStringFromSize(size)]) { $1 }
            }
        }
        canvas = size
        preferredSize = size
        zoomFactor = app.prefs.scale
        let edges = margins
        let isSkinned = surface?.skinPlan != nil
        func whole(_ length: CGFloat) -> CGFloat {
            isSkinned ? (length * zoomFactor - 0.01).rounded(.up) : (length * zoomFactor).rounded()
        }
        let extent = NSSize(
            width: whole(size.width + edges.left + edges.right),
            height: whole(size.height + edges.top + edges.bottom))
        setFrame(
            R(x: frame.minX, y: frame.maxY - extent.height, width: extent.width, height: extent.height),
            display: false)
        applyZoom()
    }
    func resizeToFit(_ size: NSSize) {
        guard let area = (screen ?? app.main.screen ?? NSScreen.main)?.visibleFrame else {
            resize(size)
            return
        }
        resize(
            NSSize(
                width: min(size.width, area.width / app.prefs.scale),
                height: min(size.height, area.height / app.prefs.scale)))
        preferredSize = logicalSize == size || surface?.skinPlan != nil ? logicalSize : size
    }
    // Move between the standard size and the size of a skin's layout.
    func adoptSkin(resizing: (NSSize) -> Void) {
        guard let view = surface else { return }
        let key = view.skinPlan == nil ? nil : view.skinKey
        guard key != layoutKey else {
            resizing(logicalSize)
            return
        }
        if layoutKey == nil { standardSize = logicalSize }
        layoutKey = key
        if let key, let layout = view.skinPlan {
            resizing(app.prefs.skinSizes?[key].map(NSSizeFromString) ?? layout.base(open: view.drawerOpen))
        } else if let size = standardSize {
            standardSize = nil
            resizing(size)
        }
    }
    func applyZoom() {
        guard let view = contentView as? Surface else { return }
        var edges = view.skinMargins
        // Windows are whole points. Stretching a skin to fill the last one would blur all of it.
        if view.skinPlan != nil {
            edges.right += max(0, frame.width / zoomFactor - logicalSize.width - edges.left - edges.right)
            edges.bottom += max(0, frame.height / zoomFactor - logicalSize.height - edges.top - edges.bottom)
        }
        view.margins = edges
        view.bounds = R(
            -edges.left, -edges.top, logicalSize.width + edges.left + edges.right,
            logicalSize.height + edges.top + edges.bottom)
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        view.needsDisplay = true
    }
    func keepOnScreen() {
        guard let area = (screen ?? app.main.screen ?? NSScreen.main)?.visibleFrame else { return }
        let x = max(area.minX, min(frame.minX, area.maxX - frame.width))
        let y = min(area.maxY, max(frame.maxY, area.minY + frame.height))
        setFrameTopLeftPoint(P(x: x, y: y))
    }
}

class Surface: NSView, SkinHost {
    let drawings = SkinDrawings()
    var movements: [String: CGAffineTransform] = [:]
    private var touched: P?
    var row: SkinRow?
    var hits: [(String, R)] = []
    private(set) static weak var painting: Surface?
    private(set) var marks: [SkinMark] = []
    private var controls: [String: SkinControl] = [:]
    override func accessibilityChildren() -> [Any]? {
        var visible = [String: SkinControl]()
        var children = super.accessibilityChildren() ?? []
        for (id, rect) in hits
        where !["drag", "resize", "divider", "sidebar", "scroll", "thumb", "hthumb", "hscroll"].contains(id)
            && visible[id] == nil && !["col:", "tree:"].contains(where: id.hasPrefix)
            && (!id.hasPrefix("pane") || id.contains(":row:"))
        {
            let control = controls[id] ?? SkinControl(id, view: self)
            control.bounds = rect
            visible[id] = control
            children.append(control)
        }
        controls = visible
        return children
    }
    var pressed = "", hover = ""
    var openHeading: String? { didSet { needsDisplay = true } }
    var origin = P.zero
    var initial = R.zero
    var margins = NSEdgeInsets()
    var size: NSSize { NSSize(width: w, height: h) }
    var w: CGFloat { bounds.width - margins.left - margins.right }
    var h: CGFloat { bounds.height - margins.top - margins.bottom }
    var content: R { R(origin: .zero, size: size) }

    var skinWindow: SkinWindow? { nil }
    var drawerOpen: Bool { false }
    var skinPlan: SkinLayout? {
        let layouts = SkinTheme.current.layouts
        return layouts.isEmpty ? nil : skinWindow.flatMap { layouts[$0] }
    }
    var skinMargins: NSEdgeInsets {
        guard skinPlan == nil, let skinWindow else { return NSEdgeInsets() }
        return SkinTheme.current.margins[skinWindow] ?? NSEdgeInsets()
    }
    var skinKey: String {
        (SkinTheme.current.folder?.lastPathComponent ?? "") + "/" + (skinWindow?.rawValue ?? "")
            + (drawerOpen ? "+drawer" : "")
    }
    private struct Fit: Equatable {
        let theme: UUID
        let size: NSSize
        let key: String
        let version: Int
    }
    private var fit: (Fit, SkinLayout)?
    var skinLayout: SkinLayout? {
        guard let plan = skinPlan, let skinWindow else { return nil }
        let key = Fit(
            theme: SkinTheme.current.id, size: size, key: skinKey,
            version: app.script?.version ?? 0)
        if let fit, fit.0 == key { return fit.1 }
        let layout = plan.fitted(
            to: size, open: drawerOpen, changes: app.script?.changes[skinWindow] ?? [:])
        fit = (key, layout)
        return layout
    }
    var tickerLine = TickerLine("", shaded: false)
    var titleStart = Date()
    var tickerLook = ""
    var tickerOverflows = false
    var lyricParts = LyricParts()
    var bandValue = 0.5
    var knob: (P, CGFloat)?
    var lastPressed = ""
    private var hold: Timer?
    var shown: [String: String] = [:]
    struct Sample {
        var time = Date.timeIntervalSinceReferenceDate
        var value: CGFloat?
    }
    private struct Live {
        let rect: R
        let art: SkinArt?
        var every: Double
        var playing: Bool
        var last = Date()
        var isDue = false
        var sample: Sample
    }
    private var live: [Live] = []
    @discardableResult
    func animate(
        _ rect: R, every: Double, playing: Bool = false, sample: Sample = Sample(), art: SkinArt? = nil
    ) -> Sample {
        guard let i = live.firstIndex(where: { $0.art === art && $0.rect == rect }) else {
            live.append(Live(rect: rect, art: art, every: every, playing: playing, sample: sample))
            return sample
        }
        live[i].every = every
        live[i].playing = playing
        if live[i].isDue || playing && app.status != .playing { live[i].sample = sample }
        live[i].isDue = false
        return live[i].sample
    }
    func refreshLive() {
        // Timers fire a little early or late, so a tick counts from half a tick before it is due.
        let slack = 0.5 / 40
        for (i, item) in live.enumerated()
        where (!item.playing || app.status == .playing) && -item.last.timeIntervalSinceNow >= item.every - slack {
            live[i].last = Date()
            live[i].isDue = true
            setNeedsDisplay(item.rect)
        }
        guard let layout = skinLayout else { return }
        for part in layout.parts {
            switch part.family {
            case "text":
                if let text = part.text, text.contains("{"), shown[part.name] != app.skinText(text) {
                    setNeedsDisplay(part.frame)
                }
            case "title", "spectrum", "clock", "seek":
                guard
                    app.status == .playing || part.family == "title" && tickerOverflows
                        || part.family == "clock" && app.status == .paused
                else { continue }
                setNeedsDisplay(part.frame.insetBy(dx: -2, dy: -max(2, part.handle.height / 2)))
            default: break
            }
        }
    }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override init(frame: R) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        registerForDraggedTypes([.fileURL, .URL, .string])
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .activeAlways],
                owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: R) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        context.setShouldAntialias(true)
        hits = []
        marks = []
        if dirtyRect.contains(bounds) { live = [] }
        Self.painting = self
        drawings.begin(in: self, whole: dirtyRect.contains(bounds))
        if content != bounds {
            SkinTheme.current.paint("frame", skinWindow?.rawValue, in: bounds)
            for edge in [
                R(bounds.minX, bounds.minY, bounds.width, margins.top),
                R(bounds.minX, h, bounds.width, margins.bottom), R(bounds.minX, 0, margins.left, h),
                R(w, 0, margins.right, h),
            ] { hit("drag", edge) }
        }
        if let layout = skinLayout {
            paintLayout(layout)
            paintOver()
        } else {
            rounded(content, clipRadius).clipped { paint() }
        }
        Self.painting = nil
        drawings.end()
        app.inspector.draw(in: self)
    }
    func mark(_ art: String?, _ rect: R, _ colors: [SkinPart]) {
        if app.inspector.isOn { marks.append(SkinMark(art: art, rect: rect, colors: colors)) }
    }
    var clipRadius: CGFloat { corner(9.1) }
    func paint() {}
    func paintOver() {}
    func hit(_ id: String, _ rect: R) { hits.append((id, rect)) }
    func target(_ point: P) -> String { hits.last(where: { $0.1.contains(point) })?.0 ?? "" }
    func point(_ event: NSEvent) -> P { convert(event.locationInWindow, from: nil) }
    // Tells the skin's script where on its canvas the pointer is.
    func touch(_ kind: String, _ id: String, _ event: NSEvent) -> Bool {
        guard id.hasPrefix("canvas."), let script = app.script, script.listens(kind, id), let part = skinLayout?.part(id)
        else { return false }
        let p = point(event).applying((movements[id] ?? .identity).inverted())
        let at = P(x: p.x - part.frame.minX, y: p.y - part.frame.minY)
        let from = touched ?? at
        let step = kind == "wheel"
            ? P(x: event.scrollingDeltaX, y: event.scrollingDeltaY) : P(x: at.x - from.x, y: at.y - from.y)
        touched = kind == "press" || kind == "drag" ? at : nil
        script.fire(kind, id, [at.x, at.y, step.x, step.y])
        needsDisplay = true
        return true
    }
    private func holds(_ id: String) -> Bool {
        ["press", "drag", "release"].contains { app.script?.listens($0, id) == true }
    }
    override func scrollWheel(with event: NSEvent) {
        if !touch("wheel", target(point(event)), event) { super.scrollWheel(with: event) }
    }
    override func mouseExited(with event: NSEvent) {
        _ = touch("leave", hover, event)
        hover = ""
        needsDisplay = true
    }
    override func mouseMoved(with event: NSEvent) {
        let id = target(point(event))
        if id != hover, hover.hasPrefix("canvas.") { _ = touch("leave", hover, event) }
        _ = touch("move", id, event)
        if id != hover {
            hover = id
            toolTip = app.hint(id)
            needsDisplay = true
            if let name = SkinArt.part(id) { app.playSound(name + ":hover", "hover") }
        }
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        origin = NSEvent.mouseLocation
        initial = window!.frame
        let p = point(event)
        pressed = target(p)
        lastPressed = pressed
        knob = nil
        if let name = SkinArt.part(pressed) { app.playSound(name, "click") }
        if pressed == "" && !app.easyMove {
            pressed = "inactive"
            return
        }
        if pressed == "drag" || pressed == "" {
            if event.clickCount == 2 {
                doubleTitle()
                return
            }
            app.beginDrag(window!)
        } else if pressed.hasPrefix("menu:") {
            showHeading(pressed)
        } else if !dragPart(p, event) {
            _ = touch("press", pressed, event)
            started(p, event)
            stopWhenHeld()
        }
        needsDisplay = true
    }
    private func stopWhenHeld() {
        let id = pressed
        guard id == "playPause" || id.hasPrefix("button.") && skinLayout?.part(id)?.action == "playPause" else { return }
        hold = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            guard let self, pressed == id, app.status != .stopped else { return }
            pressed = "inactive"
            app.stop()
            needsDisplay = true
        }
    }
    private var pressedDisplay: Bool {
        ["visual", "info", "time", "details"].contains(pressed) || pressed.hasPrefix("canvas.") && !holds(pressed)
    }
    func started(_ p: P, _ event: NSEvent) { dragged(p, event) }
    func dragged(_ p: P, _ event: NSEvent) {}
    func doubleTitle() {}
    override func mouseDragged(with event: NSEvent) {
        if target(point(event)) != pressed { hold?.invalidate() }
        let loc = NSEvent.mouseLocation
        let dx = loc.x - origin.x
        let dy = loc.y - origin.y
        if pressedDisplay && app.easyMove {
            guard hypot(dx, dy) >= 4 else { return }
            pressed = "drag"
            app.beginDrag(window!)
        }
        switch pressed {
        case "drag", "": app.drag(window!, to: P(x: initial.minX + dx, y: initial.minY + dy))
        case "resize":
            let scale = (window as? AmpWindow)?.zoomFactor ?? 1
            var extent = NSSize(width: initial.width + dx, height: initial.height - dy)
            if window === app.video { extent = app.snapped(extent, of: app.video, from: P(x: initial.minX, y: initial.maxY)) }
            let width = extent.width / scale - margins.left - margins.right
            let height = extent.height / scale - margins.top - margins.bottom
            if skinPlan != nil {
                app.resizeLayout(self, NSSize(width: width, height: height))
            } else {
                resizeWindow(width, height)
            }
        default:
            if !touch("drag", pressed, event), !dragPart(point(event), event) { dragged(point(event), event) }
        }
        needsDisplay = true
    }
    func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        (window as? AmpWindow)?.resize(NSSize(width: max(516, width), height: max(228, height)))
    }
    override func mouseUp(with event: NSEvent) {
        hold?.invalidate()
        let id = pressed
        pressed = ""
        needsDisplay = true
        if let value = app.player.slider {
            app.seek(value * app.duration)
            app.player.slider = nil
        }
        _ = touch("release", id, event)
        guard !id.isEmpty && id == target(point(event)) else { return }
        activate(id, event)
    }
    func activate(_ id: String, _ event: NSEvent) {
        if !touch("click", id, event), let name = SkinArt.part(id) { app.script?.fire("click", name) }
        if id.hasPrefix("item:") {
            clickItem(id)
        } else if id.hasPrefix("stars:"), let stars = Int(id.dropFirst(6)) {
            if let track = app.current { app.catalog.rate([track], app.catalog.rating(track) == stars ? 0 : stars) }
        } else if id.hasPrefix("button.") {
            if let action = skinLayout?.part(id)?.action { app.skinAction(action, from: self) }
        } else if !id.hasPrefix("canvas.") {
            clicked(id, event)
        }
    }
    func clicked(_ id: String, _ event: NSEvent) {
        if id == "system" || id == "presets" {
            app.popup.open(id == "system" ? "System" : "Presets", in: self, at: point(event))
        } else if id == "info" {
            app.lyrics.toggle()
            if event.clickCount == 2 { app.action(id) }
        } else {
            app.action(id)
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        app.popup.open("System", in: self, at: point(event))
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let board = sender.draggingPasteboard
        let replace = self === app.player && !NSEvent.modifierFlags.contains(.shift)
        if let urls = board.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            app.receive(urls, replace: replace)
            return true
        }
        if let s = board.string(forType: .string), let t = Track.link(s) {
            app.add([t], replace: replace)
            return true
        }
        return false
    }
    @discardableResult
    func button(_ id: String, _ text: String, _ r: R, enabled: Bool = true) -> ArtMatch {
        let down = pressed == id
        if enabled { hit(id, r) }
        let art =
            text.isEmpty
            ? Hardware.key.draw(r, id, radius: 1.5, down: down, hot: hover == id, material: .scroll)
            : Hardware.panelKey.draw(r, id, radius: min(9.5, r.height / 2), down: down, hot: hover == id)
        guard art != .own else { return art }
        let ink: NSColor = enabled ? .keyInk : NSColor.keyInk.withAlphaComponent(0.52)
        let directions = [
            "up": P(x: 0, y: -1), "down": P(x: 0, y: 1), "left": P(x: -1, y: 0), "right": P(x: 1, y: 0),
        ]
        if let direction = directions[id] {
            let center = P(x: r.midX, y: r.midY + (down ? 0.8 : 0))
            icon(id, center, down: down, hot: hover == id, off: !enabled, ink: ink) {
                triangle(center, width: 5.15, height: 7, direction: direction, ink: ink)
            }
        } else if !text.isEmpty {
            label(
                text, r.offsetBy(dx: 0, dy: down ? 1 : 0), 12.5, ink, center: true,
                menuFont: skinFont(.buttons, "Tahoma", 12.5))
        }
        return art
    }
    func titlebar(_ title: String, _ close: String, controls: Bool = false) {
        let active = NSApp.isActive ? window?.isKeyWindow == true : self === app.player
        let name =
            ["quit": "player", "pl": "playlist", "ml": "library", "video": "video"][close] ?? "dialog"
        let art = SkinTheme.current.paint(
            "titlebar", name, in: R(0, 0, w, 21.5), on: active, colors: [.title, .titleInk],
            state: ["text": title])
        if art == .none {
            NSBezierPath(rect: R(0, 0, w, 21.5)).clipped {
                let bar = rounded(R(0.45, 0.45, w - 0.9, 36), corner(9.1))
                bar.clipped {
                    rounded(R(0, 0, w, 21.5), 0).metal(
                        [0x737f99, 0x33446b, 0x23365c, 0x132448, 0x304366], .title)
                }
                bar.edge(NSColor(0x090e1d), 0.95)
                rounded(R(1.6, 1.6, w - 3.25, 36), corner(8.05)).edge(
                    NSColor(0x95a1bc).withAlphaComponent(0.64), 0.65)
                line(0.5, 21.1, w - 0.5, 21.1, NSColor(0x0c1426), 0.8)
            }
        }
        hit("drag", R(0, 0, w, 21.5))
        let length = ceil(CGFloat(title.count) * 9.0) + 11
        let x = round((w - length) / 2)
        let right: CGFloat = controls ? 55 : close == "pl" ? 41 : 26.5
        for r in [R(24, 6, x - 24, 11), R(x + length, 6, w - right - x - length, 11)]
        where art == .none && r.width > 20 {
            let slot = r.insetBy(dx: 2.5, dy: 2.0)
            Hardware.trim.draw(slot, hot: active, material: .trim)
        }
        if art != .own {
            if art == .none {
                label(title, R(x + 0.35, 1.2, length, 21.5), 13, NSColor(0x060b19), center: true, bold: true)
            }
            label(
                title, R(x, 0.3, length, 21.5), 13,
                NSColor(active ? 0xe1e5ed : 0x9da4b3, .titleInk).legible(on: NSColor(0x23365c, .title)),
                center: true,
                bold: true)
        }
        windowKey("system", R(6.5, 3.5, 14.5, 14.5))
        if controls {
            windowKey("minimize", R(w - 50, 3.5, 14.5, 14.5))
            windowKey("shade", R(w - 35.5, 3.5, 14.5, 14.5))
        }
        if close == "pl" { windowKey("shade", R(w - 35.5, 3.5, 14.5, 14.5)) }
        windowKey(close, R(w - 21, 3.5, 14.5, 14.5))
    }
    func showHeading(_ id: String) {
        guard let r = hits.first(where: { $0.0 == id })?.1 else { return }
        app.popup.open(String(id.dropFirst(5)), in: self, at: P(x: r.minX, y: r.maxY), bar: true)
    }
    func menubar(_ names: [String]) {
        if SkinTheme.current.paint("menubar", in: R(0, 21.5, w, 20.5), colors: [.menu, .menuInk]) == .none {
            fill(R(0, 21.5, w, 20.5), NSColor(0x191f2e))
            gradient(R(0.9, 21.5, w - 2.15, 19.6), 0xdce0e8, 0xffffff, .menu)
        }
        var left: CGFloat = 1
        for name in names {
            let text = name.components(separatedBy: ".").last!
            let width: CGFloat =
                ["File": 37, "Play": 42, "View": 45.5, "Help": 44.5, "Options": 61, "Playlist": 57.5, "Sort": 41][
                    text] ?? 50.5
            let r = R(left, 21.5, width, 19)
            let id = "menu:" + name
            let down = openHeading == id
            let hot = down || (openHeading == nil && hover == id)
            let theme = SkinTheme.current
            var art = ArtMatch.none
            if hot || theme.isScripted("menuTitle", text.lowercased()) || theme.art["menuTitle." + text.lowercased()] != nil {
                art = theme.paint(
                    "menuTitle", text.lowercased(), in: r, down: down, hot: hot, colors: [.menu, .menuInk],
                    ink: .menuInk, state: ["text": text])
            }
            if hot && art == .none {
                gradient(r, down ? 0x929db1 : 0xe4ecf9, down ? 0xe1e5ed : 0xb6c8e2, .menu)
                outline(r, NSColor(0x748095))
            }
            if art != .own { SkinType.heading(text, in: r) }
            hit(id, r)
            left += width
        }
    }
}

func drawScope(_ r: R, style: Int? = nil, color: Int? = nil) {
    guard app.prefs.visual != 2 else { return }
    let mode = (style ?? app.prefs.visual) == 1 ? "wave" : "bars"
    let art = SkinTheme.current.paint("spectrum", in: r, colors: [.spectrum], state: ["mode": mode])
    guard SkinTheme.current.keepsStandard(art, "spectrum") else { return }
    func tint(_ standard: Int) -> NSColor { color.map { NSColor(srgb: $0) } ?? NSColor(standard, .spectrum) }
    let meter = app.spectrum
    if (style ?? app.prefs.visual) == 1 {
        let ink = tint(0xffffff)
        if let style = app.prefs.scopeStyle {
            let width: CGFloat = r.height > 40 ? 1.5 : 1
            let count = max(2, Int(r.width / (width * (style == "dots" ? 1.5 : 1))))
            let marks = CGMutablePath()
            for i in 0..<count {
                let sample = CGFloat(meter.wave[i * (meter.wave.count - 1) / (count - 1)])
                let x = r.minX + CGFloat(i) * (r.width - width) / CGFloat(count - 1)
                let y = r.midY - sample * r.height / 2
                if style == "dots" {
                    marks.addRect(R(x, min(r.maxY - width, y - width / 2), width, width))
                } else {
                    marks.addRect(R(x, min(y, r.midY) - 0.25, width, abs(y - r.midY) + 0.5))
                }
            }
            NSGraphicsContext.current?.cgContext.setFillColor(ink.cgColor)
            NSGraphicsContext.current?.cgContext.addPath(marks)
            NSGraphicsContext.current?.cgContext.fillPath()
            return
        }
        let path = NSBezierPath()
        path.lineJoinStyle = .round
        for (i, sample) in meter.wave.enumerated() {
            let p = P(
                x: r.minX + CGFloat(i) * r.width / CGFloat(meter.wave.count - 1),
                y: r.midY - CGFloat(sample) * r.height / 2)
            if i == 0 { path.move(to: p) } else { path.line(to: p) }
        }
        ink.setStroke()
        path.stroke()
    } else {
        let thin = app.prefs.thinBands == true
        let gap: CGFloat = thin || r.height <= 40 ? 1 : 1.5
        let bands = thin ? min(75, Int((r.width + 1) / 2)) : r.height == 30 ? 18 : Spectrum.bands
        let source = thin ? meter.classic : meter.classicBars
        let tops = thin ? meter.classicPeaks : meter.classicBarPeaks
        let step = (r.width + gap) / CGFloat(bands)
        let pitch: CGFloat = r.height == 30 ? 2.5 : max(2, floor(r.height / 36))
        let rows = Int(r.height / pitch) - (pitch >= 3 ? 1 : 0)
        let body = CGMutablePath()
        let markers = CGMutablePath()
        let coloring = color == nil ? app.prefs.analyzerColors : nil
        var bars: [(R, CGFloat)] = []
        for column in 0..<bands {
            // The compact display has 18 columns. Include all 20 bands even here.
            let bins = (column * source.count / bands)..<((column + 1) * source.count / bands)
            var x = r.minX + CGFloat(column) * step
            var width = max(1, step - gap)
            if thin { (x, width) = (x.rounded(), floor(width)) }
            let count = Int((CGFloat(rows) * CGFloat(source[bins].max() ?? 0)).rounded())
            if coloring != nil, count > 0 {
                let height = CGFloat(count) * pitch
                bars.append((R(x, r.maxY - height, width, height), CGFloat(count) / CGFloat(max(1, rows))))
            }
            for j in 0..<count {
                body.addRect(R(x, r.maxY - pitch + 1 - CGFloat(j) * pitch, width, pitch - 1))
            }
            let peak = CGFloat((CGFloat(rows) * CGFloat(tops[bins].max() ?? 0)).rounded())
            if peak > 0, app.prefs.hidePeaks != true {
                markers.addRect(R(x, r.maxY - pitch + 1 - peak * pitch, width, pitch - 1))
            }
        }
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.addPath(body)
        let standard = color == nil ? SkinTheme.current.meter : []
        let meter = standard.isEmpty && coloring != nil ? [0xed1e00, 0xe9a600, 0xf4e800, 0x53e600, 0x00e000] : standard
        if let coloring, let ramp = NSGradient(colors: meter.map { NSColor(srgb: $0) }), !body.isEmpty {
            context.saveGState()
            context.clip()
            for (bar, level) in bars {
                if coloring == "fire" {
                    ramp.draw(in: R(bar.minX, bar.minY, bar.width, r.height), angle: 90)
                } else {
                    ramp.interpolatedColor(atLocation: 1 - level).setFill()
                    bar.fill()
                }
            }
            context.restoreGState()
        } else if !meter.isEmpty, !body.isEmpty {
            // Keep the gradient fixed to the meter so each level has the same
            // color as bars rise and fall, in both the player and visualizer.
            context.saveGState()
            context.clip()
            NSGradient(colors: meter.map { NSColor(srgb: $0) })?.draw(in: r, angle: 90)
            context.restoreGState()
        } else {
            context.setFillColor(tint(0xd6e6ff).cgColor)
            context.fillPath()
        }
        context.setFillColor(tint(0xffffff).cgColor)
        context.addPath(markers)
        context.fillPath()
    }
}
final class ScopeView: Surface {
    private(set) var milkdrop: MilkdropView?
    private(set) var preset: (any PresetView)?
    private func placePreset(_ area: R) {
        if preset?.kind != app.presetKind {
            preset?.removeFromSuperview()
            preset = app.makePresetView(area)
            if let preset { addSubview(preset) }
        }
        if let preset, preset.frame != area { preset.frame = area }
    }
    private func placeMilkdrop(_ area: R) {
        placePreset(area)
        guard app.showsMilkdrop, preset == nil else {
            milkdrop?.removeFromSuperview()
            milkdrop = nil
            return
        }
        let view = milkdrop ?? MilkdropView(frame: area)
        if milkdrop == nil {
            milkdrop = view
            addSubview(view)
        }
        if view.frame != area { view.frame = area }
    }
    override func paintOver() {
        placeMilkdrop(hits.last { $0.0 == "visual" }?.1 ?? .zero)
    }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, target(point(event)) == "visual" {
            app.toggleFullscreen()
        } else {
            super.mouseDown(with: event)
        }
    }
    override var skinWindow: SkinWindow? { .visualizer }
    override func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        (window as? AmpWindow)?.resize(NSSize(width: max(220, width), height: max(120, height)))
    }
    override func rightMouseDown(with event: NSEvent) {
        if target(point(event)) == "visual" {
            app.popup.open("Visualization", in: self, at: point(event))
        } else {
            super.rightMouseDown(with: event)
        }
    }
    override func paint() {
        let window = SkinTheme.current.hasArt(for: "window.visualizer") ? "visualizer" : "video"
        if SkinTheme.current.paint("window", window, in: content, colors: [.display]) == .none {
            let enclosure = rounded(content.insetBy(dx: 0.45, dy: 0.45), corner(8.65))
            enclosure.metal([0x0d1f49, 0x163268, 0x132958], .display)
            enclosure.edge(NSColor(0x0a1326), 0.9)
            Hardware.glass.draw(content, radius: corner(9.1))
        }
        titlebar("VISUALIZATION", "video")
        let area = R(9, 27, w - 18, h - 43)
        placeMilkdrop(area)
        if milkdrop == nil, preset == nil {
            ornament("visualizer", in: area) { drawScope(R(14.5, 31, w - 29, h - 48)) }
        }
        hit("visual", R(0, 21.5, w, h - 21.5))
        grip(R(w - 20.5, h - 20.5, 20.5, 20.5))
        hit("resize", R(w - 20.5, h - 20.5, 20.5, 20.5))
    }
}
