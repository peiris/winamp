import AppKit

// Shared tray, key sockets and LCD for the player windows and dialogs.
struct Footer {
    static let height: CGFloat = 34
    let left: R
    let actions: R

    init(_ size: NSSize, leftWidth: CGFloat = 135) {
        left = R(4, size.height - Self.height + 4, leftWidth, 25)
        let start = left.maxX + 4
        actions = R(start, left.minY, size.width - start - 16, left.height)
    }

    func draw() {
        for tray in [left, actions] { Hardware.linkTray.draw(tray, radius: 9) }
    }

    func leadingKey(width: CGFloat) -> R {
        R(left.minX + 5, left.minY + 4, width, 17)
    }

    func display(after width: CGFloat) -> R {
        let key = leadingKey(width: width)
        return R(key.maxX + 3, key.minY, left.maxX - key.maxX - 8, key.height)
    }
}

extension Surface {
    func footerBank(_ bank: R, keys: [(String, String, CGFloat)], enabled: (String) -> Bool = { _ in true }) {
        Hardware.linkSocket.draw(bank, radius: 5.5)
        let faces = bank.insetBy(dx: 1.7, dy: 1.7)
        let unit = (faces.width - CGFloat(keys.count - 1)) / keys.reduce(0) { $0 + $1.2 }
        var x = faces.minX
        for (id, title, width) in keys {
            let face = R(x, faces.minY, width * unit, faces.height)
            footerKey(id, title, in: face, enabled: enabled(id))
            x = face.maxX + 1
        }
    }
    func footerTrim(from x: CGFloat, to end: CGFloat, midY: CGFloat) {
        if end - x > 24 { Hardware.trim.draw(R(x + 6, midY - 2.5, end - x - 12, 5)) }
    }

    func footerDisplay(_ lcd: R, text: String) {
        let art = Hardware.searchBezel.draw(lcd, radius: 5)
        let glass = rounded(lcd.insetBy(dx: 2, dy: 2), 3)
        if art == .none { glass.metal([0x0f234e, 0x304f8d, 0x0a2050], .display) }
        glass.clipped {
            if art == .none { lcdGrid(glass.bounds, inset: 1) }
            let legend = TickerLine(text, shaded: true, role: .display)
            if legend.width <= glass.bounds.width - 2 {
                legend.draw(x: lcd.midX - legend.width / 2, midY: lcd.midY, ink: .lcdInk)
            } else {
                SkinType.micro(text, in: glass.bounds.insetBy(dx: 2, dy: 1), ink: .lcdInk)
            }
        }
    }

    func footerSocket(_ id: String, _ title: String, in rect: R, active: Bool = false) {
        Hardware.linkSocket.draw(rect, radius: 5.5)
        footerKey(id, title, in: rect.insetBy(dx: 1.7, dy: 1.7), active: active)
    }

    func footerKey(_ id: String, _ title: String, in face: R, enabled: Bool = true, active: Bool = false) {
        let menu = id == "libraryMenu"
        let down =
            pressed == id || (app.popup.owner === self && app.popup.lists.first?.accessibilityLabel() == id)
        let hot = enabled && hover == id
        let art: ArtMatch
        if enabled {
            art = Hardware.linkCap.draw(face, id, radius: 3.5, down: down || active, on: active, hot: hot)
        } else {
            let own = SkinTheme.current.hasArt(for: "cap." + SkinArt.alias(id))
            let cg = NSGraphicsContext.current?.cgContext
            cg?.saveGState()
            if own { cg?.setAlpha(0.5) }
            art = Hardware.linkCap.draw(face, id, radius: 3.5)
            cg?.restoreGState()
        }
        if enabled { hit(id, face.insetBy(dx: -0.5, dy: -3)) }
        guard art != .own else { return }
        let ink =
            enabled
            ? NSColor(hot || active ? 0x123e89 : 0x080e1b, .keyInk).legible(on: NSColor(0xe9edf5, .key))
            : NSColor.keyInk.withAlphaComponent(0.52)
        let font = skinFont(.buttons, "ArialMT", 9.5)
        let width = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        let hasIcon = face.width >= width + (menu ? 25 : 16)
        let extra: CGFloat = (hasIcon ? 12 : 0) + (menu ? 9 : 0)
        let y = face.midY + (down || active ? 0.6 : 0)
        let start = face.midX - (width + extra) / 2
        if hasIcon { footerSymbol(id, at: P(x: start + 4, y: y), ink: ink, enabled: enabled) }
        let text = R(face.minX + (hasIcon ? 12 : 0), y - 6.5, face.width - extra, 13)
        label(title, text, 9.5, ink, center: true, menuFont: font)
        if menu {
            triangle(
                P(x: face.midX + (width + extra) / 2 - 2, y: y + 0.3), width: 3, height: 5,
                direction: P(x: 0, y: 1), ink: ink)
        }
    }

    private func footerSymbol(_ id: String, at p: P, ink: NSColor, enabled: Bool) {
        let x = p.x
        let y = p.y
        switch id {
        case "accept":
            line(x - 4, y - 0.4, x - 1, y + 2.7, ink, 1.65)
            line(x - 1, y + 2.7, x + 4, y - 3.6, ink, 1.65)
        case "secondary":
            line(x - 3, y - 3, x + 3, y + 3, ink, 1.45)
            line(x - 3, y + 3, x + 3, y - 3, ink, 1.45)
        case "Sel":
            for delta: CGFloat in [-3, 0, 3] {
                fill(R(x - 4, y + delta - 0.6, 1.25, 1.2), ink)
                fill(R(x - 1.5, y + delta - 0.6, 5.5, 1.2), ink)
            }
        case "Misc":
            for n in 0..<8 {
                let angle = CGFloat(n) * .pi / 4
                fill(R(x + 3.5 * cos(angle) - 0.7, y + 3.5 * sin(angle) - 0.7, 1.4, 1.4), ink)
            }
            rounded(R(x - 2, y - 2, 4, 4), 2).edge(ink, 1.2)
        case "go", "parent":
            triangle(p, width: 5, height: 7, direction: id == "go" ? P(x: 1, y: 0) : P(x: 0, y: -1), ink: ink)
        case "home":
            polygon([P(x: x - 5, y: y), P(x: x, y: y - 4.5), P(x: x + 5, y: y)]).paint(ink)
            fill(R(x - 3, y, 6, 3.5), ink)
        case "libraryMenu", "Manage", "newFolder":
            rounded(R(x - 4, y - 2.5, 8, 5.5), 0.65).edge(ink, 1)
            fill(R(x - 4, y - 4, 4, 1.5), ink)
            line(x - 3, y - 0.6, x + 3, y - 0.6, ink, 0.8)
        case "normalVideo", "doubleVideo":
            let rect = R(x - 4.3, y - 3.2, 8.6, 6.4)
            rounded(rect, 0.8).edge(ink, 1)
            if id == "normalVideo" {
                fill(R(x - 2.8, y - 0.5, 3.6, 2.4), ink)
            } else {
                fill(rect.insetBy(dx: 1.45, dy: 1.45), ink)
            }
        case "external",
            _ where id.hasPrefix("link:"):
            let frame = NSBezierPath()
            frame.move(to: P(x: x - 0.5, y: y - 2.6))
            frame.line(to: P(x: x - 4, y: y - 2.6))
            frame.line(to: P(x: x - 4, y: y + 3.8))
            frame.line(to: P(x: x + 2.7, y: y + 3.8))
            frame.line(to: P(x: x + 2.7, y: y + 0.4))
            frame.edge(ink, 1)
            line(x - 1, y + 1, x + 3.7, y - 3.7, ink, 1.3)
            line(x + 0.8, y - 3.7, x + 3.7, y - 3.7, ink, 1.2)
            line(x + 3.7, y - 3.7, x + 3.7, y - 0.8, ink, 1.2)
        case "pause", "play":
            transportGlyph(id, center: p, compact: true, active: true)
        case "playSelection":
            if enabled {
                transportGlyph("play", center: p, compact: true, active: true)
            } else {
                triangle(p, width: 7, height: 8, direction: P(x: 1, y: 0), ink: ink)
            }
        case "enqueue", "remove", "Add", "Rem":
            rounded(R(x - 3.8, y - 3.8, 7.6, 7.6), 1.85).paint(ink)
            fill(R(x - 2.6, y - 0.55, 5.2, 1.1), .shine(.key))
            if id == "enqueue" || id == "Add" { fill(R(x - 0.55, y - 2.6, 1.1, 5.2), .shine(.key)) }
        case "bookmark":
            polygon([
                P(x: x - 3, y: y - 4), P(x: x + 3, y: y - 4), P(x: x + 3, y: y + 4),
                P(x: x, y: y + 1.8), P(x: x - 3, y: y + 4),
            ]).paint(ink)
            fill(R(x - 2, y - 2.5, 4, 0.85), .shine(.key))
        case "edit":
            line(x - 2.1, y + 2.1, x + 2.2, y - 2.2, ink, 2.6)
            line(x + 3.1, y - 3.8, x + 3.9, y - 3, ink, 1.2)
            fill(R(x - 4, y + 3, 1, 1), ink)
        case "reload":
            let arc = NSBezierPath()
            arc.appendArc(withCenter: p, radius: 3.3, startAngle: 25, endAngle: 309)
            arc.edge(ink, 1.2)
            triangle(P(x: x + 3, y: y - 2.6), width: 3.3, height: 4, direction: P(x: 0.6, y: 0.8), ink: ink)
        case "filter":
            polygon([
                P(x: x - 4.5, y: y - 3.5), P(x: x + 4.5, y: y - 3.5), P(x: x + 1, y: y + 0.5),
                P(x: x + 1, y: y + 3), P(x: x - 1, y: y + 4), P(x: x - 1, y: y + 0.5),
            ]).paint(ink)
        default: break
        }
    }
}
