import AppKit

final class ThemeList {
    private let page = 4
    private let rowHeight: CGFloat = 18.5
    private var limit: Int { max(0, SkinTheme.all.count - page) }
    private var first = 0
    private var grab: CGFloat = 0
    private(set) var selection = 0

    private func bar(_ view: PlayerView) -> LibraryScrollBar {
        LibraryScrollBar(
            viewport: R(view.eqLeft + 10, 167, 192, 81), page: CGFloat(page),
            maximum: CGFloat(limit), position: CGFloat(first))
    }
    func contains(_ point: P, in view: PlayerView) -> Bool {
        R(view.eqLeft + 6, 163, 214, 89).contains(point)
    }
    func select(_ index: Int) {
        selection = min(SkinTheme.all.count - 1, max(0, index))
        first = min(selection, max(first, selection - page + 1))
    }
    private func apply() {
        app.prefs.theme = selection
        app.configureWindows()
        app.refresh()
    }
    func click(_ id: String, double: Bool) -> Bool {
        switch id {
        case "up": first = max(0, first - 1)
        case "down": first = min(limit, first + 1)
        case "scroll", "thumb": break
        case "themeSwitch": apply()
        case "themePrevious", "themeNext":
            let n = SkinTheme.all.count
            select((app.prefs.theme + (id == "themeNext" ? 1 : -1) + n) % n)
            apply()
        default:
            guard id.hasPrefix("theme"), let i = Int(id.dropFirst(5)), SkinTheme.all.indices.contains(i)
            else { return false }
            select(i)
            if double { apply() }
        }
        return true
    }
    func key(_ code: UInt16) -> Bool {
        switch code {
        case 125: select(selection + 1)
        case 126: select(selection - 1)
        case 116: select(selection - page)
        case 121: select(selection + page)
        case 115: select(0)
        case 119: select(SkinTheme.all.count - 1)
        case 36, 76: apply()
        default: return false
        }
        return true
    }
    func scroll(_ event: NSEvent) {
        let delta = event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? rowHeight : 1)
        first = min(limit, max(0, first - Int(delta.rounded(.awayFromZero))))
    }
    func start(at p: P, in view: PlayerView) -> Bool {
        let rail = bar(view)
        switch view.pressed {
        case "thumb": grab = p.y - rail.thumb.minY
        case "scroll": first = Int(rail.pageTarget(at: p.y))
        default: return false
        }
        return true
    }
    func drag(to p: P, in view: PlayerView) {
        first = Int(bar(view).dragTarget(at: p.y, grab: grab).rounded())
    }

    func draw(in view: PlayerView) {
        let rail = bar(view)
        let list = rail.viewport
        let edge = list.maxX + LibraryScrollBar.width
        let x = view.eqLeft
        // The recessed list continues around the curved shoulder under the legend.
        let well = NSBezierPath()
        well.move(to: P(x: edge - 6, y: 163))
        well.curve(
            to: P(x: edge + 5, y: 173), controlPoint1: P(x: edge + 2, y: 163),
            controlPoint2: P(x: edge + 5, y: 165))
        well.line(to: P(x: edge + 5, y: 201))
        well.curve(
            to: P(x: edge + 32, y: 228), controlPoint1: P(x: edge + 5, y: 217),
            controlPoint2: P(x: edge + 15, y: 228))
        well.line(to: P(x: x + 302, y: 228))
        well.appendArc(withCenter: P(x: x + 302, y: 240.5), radius: 12.5, startAngle: -90, endAngle: 90)
        well.line(to: P(x: x + 12, y: 253))
        well.curve(
            to: P(x: x + 5, y: 245), controlPoint1: P(x: x + 7, y: 253), controlPoint2: P(x: x + 5, y: 250))
        well.line(to: P(x: x + 5, y: 172))
        well.curve(
            to: P(x: x + 13, y: 163), controlPoint1: P(x: x + 5, y: 166), controlPoint2: P(x: x + 8, y: 163))
        well.close()
        well.metal([0x47546d, 0x8693ad, 0x6a7890, 0x94a1b9])
        well.edge(NSColor(0x616b84), 0.8)
        fill(list, .black)
        for row in 0..<page where first + row < SkinTheme.all.count {
            let index = first + row
            let id = "theme" + String(index)
            let rect = R(list.minX + 2.5, list.minY + 3 + CGFloat(row) * rowHeight, list.width - 5, rowHeight)
            let selected = index == selection
            if selected || view.hover == id { fill(rect, NSColor(selected ? 0x637fc1 : 0x1a315b)) }
            label(SkinTheme.all[index].name, rect.insetBy(dx: 2, dy: 0), 11.5, .white, bold: selected)
            view.hit(id, rect)
        }
        rail.draw(in: view)
        let ink = NSColor(0x233053)
        let font = NSFont(name: "Arial-Black", size: 16) ?? .systemFont(ofSize: 16, weight: .black)
        let title = NSAttributedString(
            string: "COLOR", attributes: [.font: font, .kern: 1.75, .foregroundColor: ink])
        title.draw(at: P(x: x + 308 - title.size().width, y: 177))
        let subtitle = NSAttributedString(
            string: "THEMES",
            attributes: [
                .font: NSFont(name: "Arial-BoldMT", size: 10.5) ?? font, .kern: 1.2, .foregroundColor: ink,
            ])
        subtitle.draw(at: P(x: x + 307 - subtitle.size().width, y: 193))
        let arrows = R(x + 222, 233, 25, 15)
        for (i, id) in ["themePrevious", "themeNext"].enumerated() {
            let half = R(
                arrows.minX + CGFloat(i) * arrows.width / 2, arrows.minY, arrows.width / 2, arrows.height)
            NSBezierPath(rect: half).clipped {
                metalKey(arrows, down: view.pressed == id, hot: view.hover == id)
            }
            triangle(
                P(x: half.midX + (i == 0 ? 1 : -1), y: half.midY), width: 3.5, height: 5.5,
                direction: P(x: i == 0 ? -1 : 1, y: 0), ink: .black)
            view.hit(id, half.insetBy(dx: 0, dy: -3))
        }
        line(arrows.midX, arrows.minY + 1, arrows.midX, arrows.maxY - 1, ink, 0.8)
        view.button("themeSwitch", "Switch", R(x + 255, 233, 52, 15))
    }
}
