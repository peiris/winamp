import AppKit

/// The search display sits in the metal above the results, in the same coordinates
/// as the native field editor, its buttons and their accessibility frames.
struct LibrarySearch {
    static let prompt = "Search YouTube"
    private static let padding: CGFloat = 7
    private static let editorInset: CGFloat = 2
    private static let modeInset: CGFloat = 4
    private static let dividerWidth: CGFloat = 2
    private static let lensWidth: CGFloat = 10
    private static let clearWidth: CGFloat = 7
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
        let x = max(116, min(left - 1, width - 364)).rounded()
        self.init(R(x, 18.5, max(0, width - 6 - x), 19), showsModes: showsModes, inset: true)
    }
    // A skin's own layout places the search display by itself, without the metal around it.
    init(_ bounds: R, showsModes: Bool, inset: Bool = false) {
        self.bounds = bounds
        self.inset = inset
        let showsModes = showsModes && bounds.width > Self.modesWidth + 90
        self.showsModes = showsModes
        let x = bounds.minX
        let y = bounds.midY - 9
        let start = showsModes ? Self.modeInset + Self.modesWidth + Self.dividerWidth : 3
        // The native editor contributes the last two points of each gap.
        let extra = 2 * Self.padding - Self.editorInset
        submit = R(x + start, y, Self.lensWidth + extra, 17)
        let clearKey = Self.clearWidth + extra
        clear = R(bounds.maxX - 3 - clearKey, y, clearKey, 17)
        // Leave room for AppKit to snap the active text editor to backing pixels.
        field = R(submit.maxX - 1, y + 1, max(4, clear.minX - submit.maxX + 2), 15)
    }

    func draw(in view: LibraryView, filter: YouTubeMusic.Filter) {
        if inset { drawInset(in: view) }
        Self.drawGlass(bounds)
        drawControls(in: view, filter: filter)
    }
    private func drawInset(in view: LibraryView) {
        // Continue the lower edge of the menu around the inset, down to the table.
        let lip = NSBezierPath()
        let x = bounds.minX
        lip.move(to: P(x: x - 15, y: 34.65))
        lip.curve(
            to: P(x: x + 4, y: 38.2),
            controlPoint1: P(x: x - 6, y: 34.65), controlPoint2: P(x: x - 6, y: 38.2))
        lip.line(to: P(x: bounds.maxX - 3, y: 38.2))
        lip.curve(
            to: P(x: view.w - 1, y: 34.65),
            controlPoint1: P(x: bounds.maxX + 1, y: 38.2), controlPoint2: P(x: bounds.maxX + 2, y: 34.65))
        let metal = lip.copy() as! NSBezierPath
        metal.line(to: P(x: view.w - 1, y: 32))
        metal.line(to: P(x: x - 15, y: 32))
        metal.close()
        metal.metal([0xfafafc, 0xffffff, 0xc6cddc, 0x939bae], .menu)
        lip.edge(NSColor(0x32394c), 0.75)
    }
    private func drawControls(in view: LibraryView, filter: YouTubeMusic.Filter) {
        if showsModes {
            var left = bounds.minX + Self.modeInset
            for (kind, title) in Self.modes {
                let key = R(left, submit.minY, title.width + 2 * Self.padding, 17)
                let id = "music:" + kind.rawValue
                let active = kind == filter
                let down = view.pressed == id
                let hot = view.hover == id
                if active || down {
                    let lamp = rounded(key.insetBy(dx: 1, dy: 3), 1.6)
                    lamp.metal(down ? [0x749bde, 0xbdd9ff] : [0xf7fcff, 0xdceaff, 0xbad5ff], .key)
                }
                let ink =
                    active || down
                    ? NSColor(0x122d62, .keyInk).legible(on: NSColor(0xdceaff, .key))
                    : hot ? .lcdInk : NSColor.lcdInk.withAlphaComponent(0.86)
                title.draw(x: left + Self.padding, midY: key.midY, ink: ink)
                view.hit(id, key)
                left = key.maxX
            }
            let seam = submit.minX - Self.dividerWidth / 2
            line(seam - 0.5, submit.minY + 2.5, seam - 0.5, submit.maxY - 2.5, NSColor(0x091d42), 0.85)
            line(seam + 0.4, submit.minY + 2.5, seam + 0.4, submit.maxY - 2.5, NSColor(0x6a90cb), 0.65)
        }
        func ink(_ id: String) -> NSColor {
            if view.pressed == id { return NSColor.lcdInk.withAlphaComponent(0.6) }
            return view.hover == id ? .lcdInk : NSColor.lcdInk.withAlphaComponent(0.92)
        }
        magnifier(in: submit, ink: ink("searchSubmit"))
        view.hit("searchSubmit", submit)
        if view.search.stringValue.isEmpty {
            // The field editor and NSTextField cell round glyph positions differently.
            // Keep the prompt on the LCD, behind the transparent editing surface.
            label(
                Self.prompt, text, 11,
                NSColor.lcdInk.withAlphaComponent(0.9), menuFont: view.search.font)
        } else {
            let stroke = ink("searchClear")
            let center = clear.maxX - Self.padding - Self.clearWidth / 2
            for dx in [-2.7, 2.7] {
                line(center - dx, clear.midY - 2.7, center + dx, clear.midY + 2.7, stroke, 1.45)
            }
            view.hit("searchClear", clear)
        }
    }

    static func drawGlass(_ bounds: R) {
        guard Hardware.searchBezel.draw(bounds, radius: 6.5) == .none else { return }
        let glass = rounded(bounds.insetBy(dx: 2.1, dy: 2.1), 4.4)
        glass.metal([0x142851, 0x385998, 0x294980, 0x18376b, 0x0b2050, 0x1a3971], .display)
        glass.clipped { lcdGrid(glass.bounds, inset: 1) }
    }

    func magnifier(in rect: R, ink: NSColor) {
        let center = P(x: rect.minX + Self.padding + Self.lensWidth / 2, y: rect.midY)
        let lens = NSBezierPath(ovalIn: R(center.x - 4.3, center.y - 4.3, 6.1, 6.1))
        lens.move(to: P(x: center.x + 1, y: center.y + 1))
        lens.line(to: P(x: center.x + 4, y: center.y + 4))
        lens.edge(ink, 1.35)
    }
}
