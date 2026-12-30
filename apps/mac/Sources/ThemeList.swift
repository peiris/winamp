import AppKit

final class ThemeList {
    private let page = 4
    private let rowHeight: CGFloat = 22.0
    private var limit: Int { max(0, SkinTheme.all.count - page) }
    private var first = 0
    private var grab: CGFloat = 0
    private var wheelRemainder: CGFloat = 0
    private(set) var selection = 0
    private var row: Int { SkinTheme.order.firstIndex(of: selection) ?? 0 }

    private func bar(_ view: PlayerView) -> LibraryScrollBar {
        LibraryScrollBar(
            viewport: R(view.eqLeft + 12, 200.5, 230.5, 97), page: CGFloat(page),
            maximum: CGFloat(limit), position: CGFloat(first))
    }
    func contains(_ point: P, in view: PlayerView) -> Bool {
        R(view.eqLeft + 7, 195.5, 257, 107).contains(point)
    }
    func select(_ index: Int) {
        selection = min(SkinTheme.all.count - 1, max(0, index))
        first = min(row, max(first, row - page + 1))
    }
    private func move(to row: Int) {
        apply(SkinTheme.order[min(SkinTheme.order.count - 1, max(0, row))])
    }
    private func apply(_ index: Int) {
        select(index)
        guard app.prefs.theme != selection else { return }
        app.prefs.theme = selection
        app.configureWindows()
        app.save()
    }
    func click(_ id: String) -> Bool {
        switch id {
        case "up": first = max(0, first - 1)
        case "down": first = min(limit, first + 1)
        case "scroll", "thumb": break
        case "themeSwitch": apply(selection)
        case "themePrevious", "themeNext":
            let n = SkinTheme.all.count
            let current = SkinTheme.order.firstIndex(of: app.prefs.theme) ?? 0
            move(to: (current + (id == "themeNext" ? 1 : -1) + n) % n)
        default:
            guard id.hasPrefix("theme"), let i = Int(id.dropFirst(5)), SkinTheme.all.indices.contains(i)
            else { return false }
            apply(i)
        }
        return true
    }
    func key(_ code: UInt16) -> Bool {
        switch code {
        case 125: move(to: row + 1)
        case 126: move(to: row - 1)
        case 116: move(to: row - page)
        case 121: move(to: row + page)
        case 115: move(to: 0)
        case 119: move(to: SkinTheme.order.count - 1)
        case 36, 76: apply(selection)
        default: return false
        }
        return true
    }
    func scroll(_ event: NSEvent) {
        if event.phase == .began { wheelRemainder = 0 }
        wheelRemainder += event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? rowHeight : 1)
        let steps = Int(wheelRemainder)
        wheelRemainder -= CGFloat(steps)
        first = min(limit, max(0, first - steps))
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
        well.move(to: P(x: edge - 7, y: 195.5))
        well.curve(
            to: P(x: edge + 6, y: 207.5), controlPoint1: P(x: edge + 2.5, y: 195.5),
            controlPoint2: P(x: edge + 6, y: 198))
        well.line(to: P(x: edge + 6, y: 241))
        well.curve(
            to: P(x: edge + 38.5, y: 273.5), controlPoint1: P(x: edge + 6, y: 260.5),
            controlPoint2: P(x: edge + 18, y: 273.5))
        well.line(to: P(x: x + 362.5, y: 273.5))
        well.appendArc(withCenter: P(x: x + 362.5, y: 288.5), radius: 15.0, startAngle: -90, endAngle: 90)
        well.line(to: P(x: x + 14.5, y: 303.5))
        well.curve(
            to: P(x: x + 6, y: 294), controlPoint1: P(x: x + 8.5, y: 303.5), controlPoint2: P(x: x + 6, y: 300))
        well.line(to: P(x: x + 6, y: 206.5))
        well.curve(
            to: P(x: x + 15.5, y: 195.5), controlPoint1: P(x: x + 6, y: 199), controlPoint2: P(x: x + 9.5, y: 195.5))
        well.close()
        let area = R(x + 6, 195.5, 372, 108)
        ornament("themesPanel", in: area, colors: [.body]) {
            well.metal([0x47546d, 0x8693ad, 0x6a7890, 0x94a1b9])
            well.edge(NSColor(0x616b84), 0.8)
            fill(list, SkinTheme.current.isInstalled ? .listFace : .black)
        }
        let own = SkinTheme.current.isInstalled
        let highlight = NSColor(0x637fc1, .selection).legible(on: .black, minimum: 1.9)
        for row in 0..<page where first + row < SkinTheme.all.count {
            let index = SkinTheme.order[first + row]
            let id = "theme" + String(index)
            let rect = R(list.minX + 3.0, list.minY + 3.5 + CGFloat(row) * rowHeight, list.width - 6, rowHeight)
            let selected = index == selection
            view.hit(id, rect)
            let hot = view.hover == id
            let done = view.paintLine(
                .themes, rect, SkinTheme.all[index].name, on: selected, hot: hot, index: first + row
            ) { if selected || hot { fill(rect, highlight.withAlphaComponent(selected ? 1 : 0.32)) } }
            if done { continue }
            label(
                SkinTheme.all[index].name, rect.insetBy(dx: 2.5, dy: 0), 14.0,
                own ? .rowInk(selected: selected) : selected ? NSColor.white.legible(on: highlight) : .white,
                bold: selected)
        }
        rail.draw(in: view)
        let ink = NSColor(0x233053).legible(on: NSColor(0xe3e7f0))
        let font = NSFont(name: "Arial-Black", size: 19) ?? .systemFont(ofSize: 19, weight: .black)
        caption("themes", "COLOR THEMES", in: R(x + 276, 212, 94, 38), ink: ink, size: 19) {
            let title = NSAttributedString(
                string: "COLOR", attributes: [.font: font, .kern: 2.1, .foregroundColor: ink])
            title.draw(at: P(x: x + 369.5 - title.size().width, y: 212.5))
            let subtitle = NSAttributedString(
                string: "THEMES",
                attributes: [
                    .font: NSFont(name: "Arial-BoldMT", size: 12.5) ?? font, .kern: 1.45, .foregroundColor: ink,
                ])
            subtitle.draw(at: P(x: x + 368.5 - subtitle.size().width, y: 233.5))
        }
        let arrows = R(x + 266.5, 279.5, 30, 18)
        for (i, id) in ["themePrevious", "themeNext"].enumerated() {
            let half = R(
                arrows.minX + CGFloat(i) * arrows.width / 2, arrows.minY, arrows.width / 2, arrows.height)
            view.hit(id, half.insetBy(dx: 0, dy: -3.5))
            if SkinTheme.current.hasArt(for: "key." + id) {
                metalKey(half, id, down: view.pressed == id, hot: view.hover == id)
                continue
            }
            NSBezierPath(rect: half).clipped {
                metalKey(arrows, down: view.pressed == id, hot: view.hover == id)
            }
            let center = P(x: half.midX + (i == 0 ? 1 : -1), y: half.midY)
            icon(id, center, 9, down: view.pressed == id, hot: view.hover == id) {
                triangle(center, width: 4.0, height: 6.5, direction: P(x: i == 0 ? -1 : 1, y: 0), ink: .keyInk)
            }
        }
        if !SkinTheme.current.hasArt(for: "key") && !SkinTheme.current.hasArt(for: "key.themeNext") {
            line(arrows.midX, arrows.minY + 1, arrows.midX, arrows.maxY - 1, ink, 0.8)
        }
        view.button("themeSwitch", "Switch", R(x + 306, 279.5, 62.5, 18))
    }
}
