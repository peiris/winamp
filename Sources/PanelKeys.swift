import AppKit

extension PlayerView {
    // The crescent ridge runs from the top of the key to the indicator. The
    // lower edge fades back into the case before it reaches the lamp.
    private func sideRecess(_ x: CGFloat, _ y: CGFloat) {
        guard !SkinTheme.current.hasArt(for: "player"),
            SkinTheme.current.paint("hood", in: R(x - 14.5, y - 12, 42, 17), colors: [.body]) == .none
        else { return }
        func p(_ dx: CGFloat, _ dy: CGFloat) -> P { P(x: x + dx, y: y + dy) }
        let hood = NSBezierPath()
        hood.move(to: p(-13, 3.5))
        hood.curve(to: p(-3.5, -12), controlPoint1: p(-17, -5), controlPoint2: p(-12, -12))
        hood.curve(to: p(26.5, -6), controlPoint1: p(5, -12), controlPoint2: p(21.5, -9.5))
        hood.curve(to: p(27.5, 0), controlPoint1: p(27.5, -5), controlPoint2: p(29, -1))
        hood.line(to: p(13, 5))
        hood.line(to: p(-13, 3.5))
        hood.close()
        hood.clipped {
            NSGradient(colors: [
                NSColor(0x778196), NSColor(0xaab3c2), NSColor(0xdde3ee).withAlphaComponent(0),
            ])?.draw(
                from: p(0, -12), to: p(-1, 3.5),
                options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
            let shadow = NSBezierPath(ovalIn: R(x - 12, y - 9.5, 24, 18))
            shadow.paint(NSColor(0x48526b).withAlphaComponent(0.45))
        }
        let edge = NSBezierPath()
        edge.move(to: p(-13, 3.5))
        edge.curve(to: p(-3.5, -12), controlPoint1: p(-17, -5), controlPoint2: p(-12, -12))
        edge.curve(to: p(26.5, -6), controlPoint1: p(5, -12), controlPoint2: p(21.5, -9.5))
        edge.edge(NSColor.shine().withAlphaComponent(0.52), 0.72)
    }

    func paintSideControls() {
        let x = w - 36
        for (i, id) in ["repeat", "shuffle"].enumerated() {
            let y = 77.0 + CGFloat(i) * 27.5
            sideRecess(x, y)
            let down = pressed == id
            let on = i == 0 ? app.prefs.queue.loop > 0 : app.prefs.queue.shuffle
            let art = Hardware.panelKey.draw(
                R(x - 13, y - 10.0, 26.5, 20.5), id, down: down, on: on, hot: hover == id)
            let c = P(x: x, y: y + (down ? 0.6 : 0))
            if art == .own {
            } else if i == 0 {
                repeatGlyph(
                    P(x: c.x, y: c.y - 0.5), .keyInk, single: app.prefs.queue.loop == 2, on: on, down: down,
                    hot: hover == id)
            } else {
                shuffleGlyph(P(x: c.x, y: c.y - 0.25), .keyInk, on: on, down: down, hot: hover == id)
            }
            let led = P(x: w - 15.0, y: y - 2.5)
            if on && !SkinTheme.current.hasArt(for: "lamp") {
                NSGradient(
                    starting: NSColor(0x4c8eff, .glow).withAlphaComponent(0.78),
                    ending: NSColor(0x83baff, .glow).withAlphaComponent(0))?.draw(
                        in: NSBezierPath(ovalIn: R(led.x - 8.0, led.y - 8.0, 15.5, 15.5)),
                        relativeCenterPosition: .zero)
            }
            lamp(led, on: on)
            hit(id, R(w - 53, y - 12, 45.5, 25))
        }
    }

    func paintLinks() {
        // Each socket and its movable cap have their own profile. Coordinates
        // refer to the cap itself, measured from the original tray's origin.
        let tray = shaded ? R(267.5, 7, 77, 20.5) : R(w - 113, 123.5, 108, 30)
        let caps: [R] =
            shaded
            ? [R(7, 5, 17, 11), R(31, 5, 17, 11), R(53, 5, 18, 11)]
            : [R(9.5, 7, 23, 15.5), R(41, 7, 26.5, 15.5), R(72, 7, 26.5, 15.5)]
        let lip: CGFloat = shaded ? 2.0 : 2.5
        Hardware.linkTray.draw(tray)
        var left = tray.minX
        for (index, id) in ["open", "pl", "ml"].enumerated() {
            let cap = caps[index].offsetBy(dx: tray.minX, dy: tray.minY)
            let down = pressed == id
            Hardware.linkSocket.draw(cap.insetBy(dx: -lip, dy: -lip))
            let active = (id == "pl" && app.list.isVisible) || (id == "ml" && app.lib.isVisible)
            let art = Hardware.linkCap.draw(cap, id, down: down, on: active, hot: hover == id)
            if art != .own { paintLinkMark(id, in: cap, active: active, down: down) }

            // Divide only the space between faces. Never leave dead strips
            // or assign a portion of one face to its neighbor.
            let right =
                index == caps.count - 1
                ? tray.maxX : (cap.maxX + tray.minX + caps[index + 1].minX) / 2
            hit(id, R(left, tray.minY, right - left, tray.height))
            left = right
        }
    }

    private func paintLinkMark(_ id: String, in cap: R, active: Bool, down: Bool) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.translateBy(x: cap.midX, y: cap.midY + (down ? 0.65 : 0))
        if shaded { cg.scaleBy(x: 0.7, y: 0.7) }
        let ink = active ? NSColor(0x1d59ba, .active) : .keyInk
        icon(id, .zero, 14, down: down, on: active, hot: hover == id, ink: ink) {
            linkShape(id, cg, active: active)
        }
    }
    private func linkShape(_ id: String, _ cg: CGContext, active: Bool) {
        let mark = NSBezierPath()
        if id == "open" {
            mark.append(polygon([P(x: -4.2, y: 0.6), P(x: 0, y: -4.4), P(x: 4.2, y: 0.6)]))
            mark.appendRect(R(-4.2, 1.8, 8.4, 2.3))
        } else {
            // Both legends share a seven-unit cap height and a five-unit L.
            let pl = id == "pl"
            cg.translateBy(x: pl ? -7.2 : -7.7, y: -4.2)
            if pl {
                mark.move(to: P(x: 0, y: 8.4))
                mark.line(to: P(x: 0, y: 0))
                mark.line(to: P(x: 5.15, y: 0))
                mark.curve(
                    to: P(x: 6.95, y: 1.9), controlPoint1: P(x: 6.35, y: 0), controlPoint2: P(x: 6.95, y: 0.7))
                mark.line(to: P(x: 6.95, y: 3.0))
                mark.curve(
                    to: P(x: 5.15, y: 4.9), controlPoint1: P(x: 6.95, y: 4.2), controlPoint2: P(x: 6.35, y: 4.9))
                mark.line(to: P(x: 2.05, y: 4.9))
                mark.line(to: P(x: 2.05, y: 8.4))
                mark.close()
                mark.windingRule = .evenOdd
                mark.append(rounded(R(2.05, 1.3, 2.95, 2.3), 0.5))
            } else {
                mark.append(
                    polygon([
                        P(x: 0, y: 8.4), P(x: 0, y: 0), P(x: 1.65, y: 0), P(x: 4.1, y: 3.7),
                        P(x: 6.6, y: 0), P(x: 8.15, y: 0), P(x: 8.15, y: 8.4), P(x: 6.2, y: 8.4),
                        P(x: 6.2, y: 3.35), P(x: 4.1, y: 6.3), P(x: 2.0, y: 3.35), P(x: 2.0, y: 8.4),
                    ]))
            }
            let l: CGFloat = pl ? 8.4 : 9.6
            mark.append(
                polygon([
                    P(x: l, y: 0), P(x: l + 2.05, y: 0), P(x: l + 2.05, y: 7.1),
                    P(x: l + 6, y: 7.1), P(x: l + 6, y: 8.4), P(x: l, y: 8.4),
                ]))
        }
        cg.translateBy(x: 0, y: 0.55)
        mark.paint(NSColor.shine(.key).withAlphaComponent(0.86))
        cg.translateBy(x: 0, y: -0.55)
        if !active && SkinTheme.current.isPreset {
            mark.paint(.keyInk)
            return
        }
        mark.metal(
            active ? [0x123987, 0x1d59ba, 0x2a60ac] : [0x05060c, 0x121520, 0x303341],
            active ? .active : .keyInk)
    }
}
