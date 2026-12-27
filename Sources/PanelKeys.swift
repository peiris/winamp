import AppKit

extension PlayerView {
    // The crescent ridge runs from the top of the key to the indicator. The
    // lower edge fades back into the case before it reaches the lamp.
    private func sideRecess(_ x: CGFloat, _ y: CGFloat) {
        guard !SkinTheme.current.hasArt(for: "player"),
            SkinTheme.current.paint("hood", in: R(x - 12, y - 10, 35, 14), colors: [.body]) == .none
        else { return }
        func p(_ dx: CGFloat, _ dy: CGFloat) -> P { P(x: x + dx, y: y + dy) }
        let hood = NSBezierPath()
        hood.move(to: p(-11, 3))
        hood.curve(to: p(-3, -10), controlPoint1: p(-14, -4), controlPoint2: p(-10, -10))
        hood.curve(to: p(22, -5), controlPoint1: p(4, -10), controlPoint2: p(18, -8))
        hood.curve(to: p(23, 0), controlPoint1: p(23, -4), controlPoint2: p(24, -1))
        hood.line(to: p(11, 4))
        hood.line(to: p(-11, 3))
        hood.close()
        hood.clipped {
            NSGradient(colors: [
                NSColor(0x778196), NSColor(0xaab3c2), NSColor(0xdde3ee).withAlphaComponent(0),
            ])?.draw(
                from: p(0, -10), to: p(-1, 3),
                options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
            let shadow = NSBezierPath(ovalIn: R(x - 10, y - 8, 20, 15))
            shadow.paint(NSColor(0x48526b).withAlphaComponent(0.45))
        }
        let edge = NSBezierPath()
        edge.move(to: p(-11, 3))
        edge.curve(to: p(-3, -10), controlPoint1: p(-14, -4), controlPoint2: p(-10, -10))
        edge.curve(to: p(22, -5), controlPoint1: p(4, -10), controlPoint2: p(18, -8))
        edge.edge(NSColor.shine().withAlphaComponent(0.52), 0.72)
    }

    func paintSideControls() {
        let x = w - 30
        for (i, id) in ["repeat", "shuffle"].enumerated() {
            let y = 64.0 + CGFloat(i) * 23
            sideRecess(x, y)
            let down = pressed == id
            let on = i == 0 ? app.prefs.queue.loop > 0 : app.prefs.queue.shuffle
            let art = Hardware.panelKey.draw(
                R(x - 11, y - 8.5, 22, 17), id, down: down, on: on, hot: hover == id)
            let c = P(x: x, y: y + (down ? 0.6 : 0))
            if art == .own {
            } else if i == 0 {
                repeatGlyph(P(x: c.x, y: c.y - 0.5), .keyInk, single: app.prefs.queue.loop == 2)
            } else {
                shuffleGlyph(P(x: c.x, y: c.y - 0.25), .keyInk)
            }
            let led = P(x: w - 12.5, y: y - 2)
            if on && !SkinTheme.current.hasArt(for: "lamp") {
                NSGradient(
                    starting: NSColor(0x4c8eff, .glow).withAlphaComponent(0.78),
                    ending: NSColor(0x83baff, .glow).withAlphaComponent(0))?.draw(
                        in: NSBezierPath(ovalIn: R(led.x - 6.5, led.y - 6.5, 13, 13)),
                        relativeCenterPosition: .zero)
            }
            lamp(led, on: on)
            hit(id, R(w - 44, y - 10, 38, 21))
        }
    }

    func paintLinks() {
        // Each socket and its movable cap have their own profile. Coordinates
        // refer to the cap itself, measured from the original tray's origin.
        let tray = shaded ? R(223, 6, 64, 17) : R(w - 94, 103, 90, 25)
        let caps: [R] =
            shaded
            ? [R(6, 4, 14, 9), R(26, 4, 14, 9), R(44, 4, 15, 9)]
            : [R(8, 6, 19, 13), R(34, 6, 22, 13), R(60, 6, 22, 13)]
        let lip: CGFloat = shaded ? 1.5 : 2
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
        cg.translateBy(x: cap.midX, y: cap.midY + (down ? 0.55 : 0))
        if shaded { cg.scaleBy(x: 0.7, y: 0.7) }

        let mark = NSBezierPath()
        if id == "open" {
            mark.append(polygon([P(x: -3.5, y: 0.5), P(x: 0, y: -3.65), P(x: 3.5, y: 0.5)]))
            mark.appendRect(R(-3.5, 1.5, 7, 1.9))
        } else {
            // Both legends share a seven-unit cap height and a five-unit L.
            let pl = id == "pl"
            cg.translateBy(x: pl ? -6 : -6.4, y: -3.5)
            if pl {
                mark.move(to: P(x: 0, y: 7))
                mark.line(to: P(x: 0, y: 0))
                mark.line(to: P(x: 4.3, y: 0))
                mark.curve(
                    to: P(x: 5.8, y: 1.6), controlPoint1: P(x: 5.3, y: 0), controlPoint2: P(x: 5.8, y: 0.6))
                mark.line(to: P(x: 5.8, y: 2.5))
                mark.curve(
                    to: P(x: 4.3, y: 4.1), controlPoint1: P(x: 5.8, y: 3.5), controlPoint2: P(x: 5.3, y: 4.1))
                mark.line(to: P(x: 1.7, y: 4.1))
                mark.line(to: P(x: 1.7, y: 7))
                mark.close()
                mark.windingRule = .evenOdd
                mark.append(rounded(R(1.7, 1.1, 2.45, 1.9), 0.42))
            } else {
                mark.append(
                    polygon([
                        P(x: 0, y: 7), P(x: 0, y: 0), P(x: 1.36, y: 0), P(x: 3.4, y: 3.08),
                        P(x: 5.5, y: 0), P(x: 6.8, y: 0), P(x: 6.8, y: 7), P(x: 5.15, y: 7),
                        P(x: 5.15, y: 2.8), P(x: 3.4, y: 5.25), P(x: 1.65, y: 2.8), P(x: 1.65, y: 7),
                    ]))
            }
            let l: CGFloat = pl ? 7 : 8
            mark.append(
                polygon([
                    P(x: l, y: 0), P(x: l + 1.7, y: 0), P(x: l + 1.7, y: 5.9),
                    P(x: l + 5, y: 5.9), P(x: l + 5, y: 7), P(x: l, y: 7),
                ]))
        }
        cg.translateBy(x: 0, y: 0.45)
        mark.paint(NSColor.shine(.key).withAlphaComponent(0.86))
        cg.translateBy(x: 0, y: -0.45)
        if !active && SkinTheme.current.isPreset {
            mark.paint(.keyInk)
            return
        }
        mark.metal(
            active ? [0x123987, 0x1d59ba, 0x2a60ac] : [0x05060c, 0x121520, 0x303341],
            active ? .active : .keyInk)
    }
}
