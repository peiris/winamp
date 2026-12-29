import AppKit

// Shared tray, key sockets and LCD for the player windows and dialogs.
struct Footer {
    static let height: CGFloat = 41
    let left: R
    let actions: R

    init(_ size: NSSize, leftWidth: CGFloat = 162) {
        left = R(5, size.height - Self.height + 5, leftWidth, 30)
        let start = left.maxX + 5
        actions = R(start, left.minY, size.width - start - 19, left.height)
    }

    func draw() {
        for tray in [left, actions] { Hardware.linkTray.draw(tray, radius: 11) }
    }

    func leadingKey(width: CGFloat) -> R {
        R(left.minX + 6, left.minY + 5, width, 20.5)
    }

    func display(after width: CGFloat) -> R {
        let key = leadingKey(width: width)
        return R(key.maxX + 3.5, key.minY, left.maxX - key.maxX - 9.5, key.height)
    }
}

extension Surface {
    func footerBank(
        _ bank: R, keys: [(String, String, CGFloat)], symbolsOnly: Bool = false,
        enabled: (String) -> Bool = { _ in true }
    ) {
        Hardware.linkSocket.draw(bank, radius: 6.5)
        let faces = bank.insetBy(dx: 2.05, dy: 2.05)
        let unit = (faces.width - CGFloat(keys.count - 1)) / keys.reduce(0) { $0 + $1.2 }
        var x = faces.minX
        for (id, title, width) in keys {
            let face = R(x, faces.minY, width * unit, faces.height)
            footerKey(id, symbolsOnly ? "" : title, in: face, enabled: enabled(id))
            x = face.maxX + 1
        }
    }
    func footerTrim(from x: CGFloat, to end: CGFloat, midY: CGFloat) {
        if end - x > 29 { Hardware.trim.draw(R(x + 7, midY - 3.0, end - x - 14.5, 6)) }
    }

    func footerDisplay(_ lcd: R, text: String, as id: String = "footer") {
        guard lcd.width >= 24, lcd.height > 5 else { return }
        let art = Hardware.searchBezel.draw(lcd, id, radius: 6, state: ["text": text])
        if SkinTheme.current.isScripted("miniDisplay", id), art == .own { return }
        let glass = rounded(lcd.insetBy(dx: 2.5, dy: 2.5), 3.5)
        if art == .none { glass.metal([0x0f234e, 0x304f8d, 0x0a2050], .display) }
        glass.clipped {
            if art == .none { lcdGrid(glass.bounds, inset: 1) }
            let legend = TickerLine(text, shaded: true, role: .display)
            if legend.width <= glass.bounds.width - 2.5 {
                legend.draw(x: lcd.midX - legend.width / 2, midY: lcd.midY, ink: .lcdInk)
            } else {
                SkinType.micro(text, in: glass.bounds.insetBy(dx: 2.5, dy: 1), ink: .lcdInk)
            }
        }
    }

    func footerSocket(_ id: String, _ title: String, in rect: R, active: Bool = false) {
        Hardware.linkSocket.draw(rect, radius: 6.5)
        footerKey(id, title, in: rect.insetBy(dx: 2.05, dy: 2.05), active: active)
    }

    func footerKey(_ id: String, _ title: String, in face: R, enabled: Bool = true, active: Bool = false) {
        let menu = id == "libraryMenu" || id == "Manage"
        let down =
            pressed == id || (app.popup.owner === self && app.popup.lists.first?.accessibilityLabel() == id)
        let hot = enabled && hover == id
        let art: ArtMatch
        if enabled {
            art = Hardware.linkCap.draw(
                face, id, radius: 4.0, down: down, on: active, hot: hot, sunk: active,
                state: ["text": title, "menu": menu])
        } else {
            let own =
                SkinTheme.current.hasArt(for: "cap." + SkinArt.alias(id))
                && !SkinTheme.current.isScripted("cap", id)
            let cg = NSGraphicsContext.current?.cgContext
            cg?.saveGState()
            if own { cg?.setAlpha(0.5) }
            art = Hardware.linkCap.draw(face, id, radius: 4.0, off: true, state: ["text": title, "menu": menu])
            cg?.restoreGState()
        }
        if enabled { hit(id, face.insetBy(dx: -0.5, dy: -3.5)) }
        guard art != .own else { return }
        let ink =
            enabled
            ? NSColor(hot || active ? 0x123e89 : 0x080e1b, .keyInk).legible(on: NSColor(0xe9edf5, .key))
            : NSColor.keyInk.withAlphaComponent(0.52)
        let size = min(11.5, face.height * 0.7)
        let font = skinFont(.buttons, "ArialMT", size)
        let width = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        let plain = id == "any" || id == "find" || id.hasPrefix("Smart:")
        let hasIcon = !plain && face.width >= width + (menu ? 34 : 19)
        let extra: CGFloat = (hasIcon ? title.isEmpty ? 9.5 : 14.5 : 0) + (menu ? 11 : 0)
        let y = face.midY + (down || active ? 0.6 : 0)
        let start = face.midX - (width + extra) / 2
        if hasIcon {
            let place = P(x: start + 5, y: y)
            if ["play", "pause", "playSelection"].contains(id) {
                footerSymbol(id, at: place, ink: ink, enabled: enabled)
            } else {
                icon(
                    id.hasPrefix("link:") ? "external" : id, place, 12, down: down, on: active, hot: hot,
                    off: !enabled, ink: ink
                ) { footerSymbol(id, at: place, ink: ink, enabled: enabled) }
            }
        }
        let text = R(face.minX + (hasIcon ? 14.5 : 0), y - 8.0, face.width - extra, 15.5)
        label(title, text, size, ink, center: true, menuFont: font)
        if menu {
            let place = P(x: face.midX + (width + extra) / 2 - 2.5, y: y + 0.3)
            icon("menuButton", place, 8, down: down, hot: hot, ink: ink) {
                triangle(place, width: 3.5, height: 6, direction: P(x: 0, y: 1), ink: ink)
            }
        }
    }

    private func footerSymbol(_ id: String, at p: P, ink: NSColor, enabled: Bool) {
        let x = p.x
        let y = p.y
        switch id {
        case "accept":
            line(x - 4.8, y - 0.5, x - 1.2, y + 3.25, ink, 2.0)
            line(x - 1.2, y + 3.25, x + 4.8, y - 4.3, ink, 2.0)
        case "secondary":
            line(x - 3.6, y - 3.6, x + 3.6, y + 3.6, ink, 1.75)
            line(x - 3.6, y + 3.6, x + 3.6, y - 3.6, ink, 1.75)
        case "Sel":
            for delta: CGFloat in [-3.6, 0, 3.6] {
                fill(R(x - 4.8, y + delta - 0.7, 1.5, 1.45), ink)
                fill(R(x - 1.8, y + delta - 0.7, 6.6, 1.45), ink)
            }
        case "Misc":
            for n in 0..<8 {
                let angle = CGFloat(n) * .pi / 4
                fill(R(x + 4.2 * cos(angle) - 0.85, y + 4.2 * sin(angle) - 0.85, 1.7, 1.7), ink)
            }
            rounded(R(x - 2.4, y - 2.4, 4.8, 4.8), 2.4).edge(ink, 1.45)
        case "go", "parent":
            triangle(p, width: 6, height: 8.4, direction: id == "go" ? P(x: 1, y: 0) : P(x: 0, y: -1), ink: ink)
        case "home":
            polygon([P(x: x - 6, y: y), P(x: x, y: y - 5.4), P(x: x + 6, y: y)]).paint(ink)
            fill(R(x - 3.6, y, 7.2, 4.2), ink)
        case "libraryMenu", "Manage", "newFolder":
            rounded(R(x - 4.8, y - 3.0, 9.6, 6.6), 0.8).edge(ink, 1)
            fill(R(x - 4.8, y - 4.8, 4.8, 1.8), ink)
            line(x - 3.6, y - 0.7, x + 3.6, y - 0.7, ink, 0.8)
        case "normalVideo", "doubleVideo":
            let rect = R(x - 5.15, y - 3.85, 10.3, 7.7)
            rounded(rect, 0.95).edge(ink, 1)
            if id == "normalVideo" {
                fill(R(x - 3.35, y - 0.6, 4.3, 2.9), ink)
            } else {
                fill(rect.insetBy(dx: 1.75, dy: 1.75), ink)
            }
        case "fullscreen":
            for (dx, dy) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
                let corner = P(x: x + dx * 4.6, y: y + dy * 3.8)
                line(corner.x, corner.y, corner.x - dx * 3, corner.y, ink, 1.2)
                line(corner.x, corner.y, corner.x, corner.y - dy * 3, ink, 1.2)
            }
        case "external",
            _ where id.hasPrefix("link:"):
            let frame = NSBezierPath()
            frame.move(to: P(x: x - 0.6, y: y - 3.1))
            frame.line(to: P(x: x - 4.8, y: y - 3.1))
            frame.line(to: P(x: x - 4.8, y: y + 4.55))
            frame.line(to: P(x: x + 3.25, y: y + 4.55))
            frame.line(to: P(x: x + 3.25, y: y + 0.5))
            frame.edge(ink, 1)
            line(x - 1.2, y + 1.2, x + 4.45, y - 4.45, ink, 1.55)
            line(x + 0.95, y - 4.45, x + 4.45, y - 4.45, ink, 1.45)
            line(x + 4.45, y - 4.45, x + 4.45, y - 0.95, ink, 1.45)
        case "pause", "play":
            transportGlyph(id, center: p, compact: true, active: true)
        case "playSelection":
            if enabled {
                transportGlyph("play", center: p, compact: true, active: true)
            } else {
                icon("play", p, 12, off: true, ink: ink) {
                    triangle(p, width: 8.4, height: 9.6, direction: P(x: 1, y: 0), ink: ink)
                }
            }
        case "enqueue", "remove", "Add", "Rem":
            rounded(R(x - 4.55, y - 4.55, 9.1, 9.1), 2.2).paint(ink)
            fill(R(x - 3.1, y - 0.65, 6.25, 1.3), .shine(.key))
            if id == "enqueue" || id == "Add" { fill(R(x - 0.65, y - 3.1, 1.3, 6.25), .shine(.key)) }
        case "bookmark":
            polygon([
                P(x: x - 3.6, y: y - 4.8), P(x: x + 3.6, y: y - 4.8), P(x: x + 3.6, y: y + 4.8),
                P(x: x, y: y + 2.15), P(x: x - 3.6, y: y + 4.8),
            ]).paint(ink)
            fill(R(x - 2.4, y - 3.0, 4.8, 1.0), .shine(.key))
        case "edit":
            line(x - 2.5, y + 2.5, x + 2.65, y - 2.65, ink, 3.1)
            line(x + 3.7, y - 4.55, x + 4.7, y - 3.6, ink, 1.45)
            fill(R(x - 4.8, y + 3.6, 1.2, 1.2), ink)
        case "reload":
            let arc = NSBezierPath()
            arc.appendArc(withCenter: p, radius: 3.95, startAngle: 25, endAngle: 309)
            arc.edge(ink, 1.45)
            triangle(P(x: x + 3.6, y: y - 3.1), width: 3.95, height: 4.8, direction: P(x: 0.6, y: 0.8), ink: ink)
        case "filter":
            polygon([
                P(x: x - 5.4, y: y - 4.2), P(x: x + 5.4, y: y - 4.2), P(x: x + 1.2, y: y + 0.6),
                P(x: x + 1.2, y: y + 3.6), P(x: x - 1.2, y: y + 4.8), P(x: x - 1.2, y: y + 0.6),
            ]).paint(ink)
        default: break
        }
    }
}
