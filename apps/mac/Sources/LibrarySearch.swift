import AppKit

/// The search display sits in the metal above the results, in the same coordinates
/// as the native field editor, its buttons and their accessibility frames.
struct LibrarySearch {
    static let prompt = "Search YouTube"
    var prompt = Self.prompt
    private static let padding: CGFloat = 8.5
    private static let editorInset: CGFloat = 2.5
    private static let modeInset: CGFloat = 5
    private static let dividerWidth: CGFloat = 2.5
    private static let lensWidth: CGFloat = 12
    private static let clearWidth: CGFloat = 8.5
    private static let modes: [(YouTubeMusic.Filter, TickerLine)] =
        YouTubeMusic.Filter.allCases.map { ($0, TickerLine($0.rawValue, shaded: true)) }
    private static let modesWidth = modes.reduce(CGFloat.zero) { $0 + $1.1.width + 2 * padding }
    let bounds: R
    let showsModes: Bool
    let submit: R
    let field: R
    let clear: R
    private let inset: Bool
    var editor: R { field.insetBy(dx: 1, dy: 1) }
    var text: R { editor.insetBy(dx: Self.editorInset, dy: 0) }

    init(left: CGFloat, width: CGFloat, showsModes: Bool) {
        let x = max(139, left - 1).rounded()
        self.init(R(x, 22.0, max(0, width - 7 - x), 23), showsModes: showsModes, inset: true)
    }
    // A skin's own layout places the search display by itself, without the metal around it.
    init(_ bounds: R, showsModes: Bool, inset: Bool = false) {
        self.bounds = bounds
        self.inset = inset
        let showsModes = showsModes && bounds.width > Self.modesWidth + 108
        self.showsModes = showsModes
        let x = bounds.minX
        let y = bounds.midY - 11
        let start = showsModes ? Self.modeInset + Self.modesWidth + Self.dividerWidth : 3.5
        // The native editor contributes the last two points of each gap.
        let extra = 2 * Self.padding - Self.editorInset
        submit = R(x + start, y, Self.lensWidth + extra, 20.5)
        let clearKey = Self.clearWidth + extra
        clear = R(bounds.maxX - 3.5 - clearKey, y, clearKey, 20.5)
        // Leave room for AppKit to snap the active text editor to backing pixels.
        field = R(submit.maxX - 1, y + 1, max(5, clear.minX - submit.maxX + 2.5), 18)
    }

    func draw(in view: LibraryView, filter: YouTubeMusic.Filter) {
        if inset { drawInset(in: view) }
        Self.drawGlass(bounds, "search")
        drawControls(in: view, filter: filter)
    }
    private func drawInset(in view: LibraryView) {
        guard
            SkinTheme.current.paint(
                "searchLip", in: R(bounds.minX - 18, 38.5, view.w - bounds.minX + 17, 8), colors: [.menu]) == .none
        else { return }
        // Continue the lower edge of the menu around the inset, down to the table.
        let lip = NSBezierPath()
        let x = bounds.minX
        lip.move(to: P(x: x - 18, y: 41.6))
        lip.curve(
            to: P(x: x + 5, y: 45.85),
            controlPoint1: P(x: x - 7, y: 41.6), controlPoint2: P(x: x - 7, y: 45.85))
        lip.line(to: P(x: bounds.maxX - 3.5, y: 45.85))
        lip.curve(
            to: P(x: view.w - 1, y: 41.6),
            controlPoint1: P(x: bounds.maxX + 1, y: 45.85), controlPoint2: P(x: bounds.maxX + 2.5, y: 41.6))
        let metal = lip.copy() as! NSBezierPath
        metal.line(to: P(x: view.w - 1, y: 38.5))
        metal.line(to: P(x: x - 18, y: 38.5))
        metal.close()
        metal.metal([0xfafafc, 0xffffff, 0xc6cddc, 0x939bae], .menu)
        lip.edge(NSColor(0x32394c), 0.75)
    }
    private func drawControls(in view: LibraryView, filter: YouTubeMusic.Filter) {
        if showsModes {
            var left = bounds.minX + Self.modeInset
            for (kind, title) in Self.modes {
                let key = R(left, submit.minY, title.width + 2 * Self.padding, 20.5)
                let id = "music:" + kind.rawValue
                let active = kind == filter
                let down = view.pressed == id
                let hot = view.hover == id
                view.hit(id, key)
                let art = SkinTheme.current.paint(
                    "segment", kind.rawValue.lowercased(), in: key, down: down, on: active, hot: hot,
                    colors: [.key, .keyInk, .digits], ink: .lcdInk, state: ["text": kind.rawValue])
                left = key.maxX
                if art == .own { continue }
                if art == .none && (active || down) {
                    let lamp = rounded(key.insetBy(dx: 1, dy: 3.5), 1.9)
                    lamp.metal(down ? [0x749bde, 0xbdd9ff] : [0xf7fcff, 0xdceaff, 0xbad5ff], .key)
                }
                let ink =
                    active || down
                    ? NSColor(0x122d62, .keyInk).legible(on: NSColor(0xdceaff, .key))
                    : hot ? .lcdInk : NSColor.lcdInk.withAlphaComponent(0.86)
                title.draw(x: key.minX + Self.padding, midY: key.midY, ink: ink)
            }
            let seam = submit.minX - Self.dividerWidth / 2
            ornament("segmentLine", in: R(seam - 1, submit.minY + 2.5, 2, submit.height - 5), colors: [.display]) {
                line(seam - 0.5, submit.minY + 3.0, seam - 0.5, submit.maxY - 3.0, NSColor(0x091d42), 0.85)
                line(seam + 0.4, submit.minY + 3.0, seam + 0.4, submit.maxY - 3.0, NSColor(0x6a90cb), 0.65)
            }
        }
        func ink(_ id: String) -> NSColor {
            if view.pressed == id { return NSColor.lcdInk.withAlphaComponent(0.6) }
            return view.hover == id ? .lcdInk : NSColor.lcdInk.withAlphaComponent(0.92)
        }
        magnifier(in: submit, ink: ink("searchSubmit"), hot: view.hover == "searchSubmit")
        view.hit("searchSubmit", submit)
        if view.search.stringValue.isEmpty {
            // The field editor and NSTextField cell round glyph positions differently.
            // Keep the prompt on the LCD, behind the transparent editing surface.
            label(
                text.width < 108 ? "Search" : prompt, text, 13,
                NSColor.lcdInk.withAlphaComponent(0.9), menuFont: view.search.font, as: "search")
        } else {
            let stroke = ink("searchClear")
            let center = clear.maxX - Self.padding - Self.clearWidth / 2
            icon("clear", P(x: center, y: clear.midY), 11, hot: view.hover == "searchClear", ink: stroke) {
                for dx in [-3.25, 3.25] {
                    line(center - dx, clear.midY - 3.25, center + dx, clear.midY + 3.25, stroke, 1.75)
                }
            }
            view.hit("searchClear", clear)
        }
    }

    static func drawGlass(_ bounds: R, _ id: String = "field") {
        guard Hardware.searchBezel.draw(bounds, id, radius: 8.0) == .none else { return }
        let glass = rounded(bounds.insetBy(dx: 2.5, dy: 2.5), 5.3)
        glass.metal([0x142851, 0x385998, 0x294980, 0x18376b, 0x0b2050, 0x1a3971], .display)
        glass.clipped { lcdGrid(glass.bounds, inset: 1) }
    }

    func magnifier(in rect: R, ink: NSColor, hot: Bool = false) {
        let center = P(x: rect.minX + Self.padding + Self.lensWidth / 2, y: rect.midY)
        icon("search", center, 13, hot: hot, ink: ink) { lens(center, ink) }
    }
    private func lens(_ center: P, _ ink: NSColor) {
        let lens = NSBezierPath(ovalIn: R(center.x - 5.15, center.y - 5.15, 7.3, 7.3))
        lens.move(to: P(x: center.x + 1, y: center.y + 1))
        lens.line(to: P(x: center.x + 5, y: center.y + 5))
        lens.edge(ink, 1.6)
    }
}
