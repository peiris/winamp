import AppKit

extension PlayerView {
    // The skin fits a timer first, then a ticker, then the analyzer as the user widens the strip.
    private var shadeWidth: CGFloat { (window as? AmpWindow)?.logicalSize.width ?? w }
    var shadeDisplay: R { shadeWidth > 413 ? R(299, 2, w - 356, 22) : .zero }

    func paintShade() {
        let art = SkinTheme.current.paint("windowshade", "player", in: content, colors: [.body]) != .none
        if !art {
            let body = rounded(content.insetBy(dx: 0.5, dy: 0.5), corner(7.1))
            body.metal([0xf7f9ff, 0xdce0e9, 0x969fb1, 0x5a6374, 0x788396])
            paintShadeShelf()
            Hardware.casing.draw(content, radius: corner(7.6))
            body.edge(NSColor(0x121725), 1)
        }
        hit("drag", content)
        windowKey("system", R(5.5, 3.5, 12, 11))
        for (i, id) in commands.enumerated() {
            let outer = i == 0 || i == 4
            let x: CGFloat = [36, 57.5, 79.5, 101.5, 123][i]
            let size: CGFloat = outer ? 16 : 19.5
            let key = R(x - size / 2, 12.5 - size / 2, size, size)
            let active =
                (id == "play" && app.status == .playing) || (id == "pause" && app.status == .paused)
                || (id == "stop" && app.status == .stopped)
            let art = metalKey(
                key, id, as: "transport", down: pressed == id, on: active, hot: hover == id)
            if art != .own {
                transportGlyph(
                    id, center: P(x: x, y: pressed == id ? 13 : 12.4), compact: true, active: active)
            }
            hit(id, R(24.5 + CGFloat(i) * 22, 1, 22, 23))
        }
        paintVolume()
        paintLinks()
        tickerOverflows = false
        if !shadeDisplay.isEmpty { paintShadeDisplay(shadeDisplay) }

        // The original resize ridges stand between the LCD and window controls.
        let x = w - 53
        for i in 0..<4 where !art {
            let offset = CGFloat(i) * 2
            line(x + offset, 6 + offset, x + offset, 19 - offset, .shine(), 1)
            line(x + offset - 0.6, 5.5 + offset, x + offset - 0.6, 18.5 - offset, NSColor(0x3c455b), 0.9)
        }
        hit("resize", R(w - 56, 1, 13, 23))
        hit("resize", R(w - 15, 17, 15, 8))
        windowKey("minimize", R(w - 41.5, 3.5, 12, 11))
        windowKey("shade", R(w - 29.5, 3.5, 12, 11))
        windowKey("quit", R(w - 17.5, 3.5, 12, 11))
    }

    private func paintShadeShelf() {
        let shelf = NSBezierPath()
        shelf.move(to: P(x: 128, y: 24))
        shelf.curve(to: P(x: 151, y: 5), controlPoint1: P(x: 144, y: 24), controlPoint2: P(x: 137, y: 5))
        shelf.line(to: P(x: 280, y: 5))
        shelf.curve(to: P(x: 301, y: 24), controlPoint1: P(x: 294, y: 5), controlPoint2: P(x: 287, y: 24))
        shelf.close()
        shelf.edge(NSColor(0x283041).withAlphaComponent(0.42), 2)
        shelf.metal([0xffffff, 0xe5e9f1, 0xc5ccdb, 0xb7bfce, 0xe1e5ef, 0xf0f3fa], .shelf)
        shelf.edge(NSColor(0x404959), 0.8)
    }

    private func paintShadeDisplay(_ r: R) {
        let lcd = R(r.minX + 3, 4, r.width - 6, 14)
        let screen = rounded(lcd, 3.2)
        let frame = lcd.insetBy(dx: -1.8, dy: -1.8)
        let art =
            SkinTheme.current.paint("miniDisplay", in: frame, colors: [.display, .digits]) != .none
        if !art {
            Hardware.socket.draw(frame, radius: 5)
            screen.metal([0x152a54, 0x335594, 0x1a366a, 0x0c214c], .display)
            screen.edge(NSColor(0x071431), 0.8)
        }
        screen.clipped {
            for y in stride(from: 5.5, through: 16, by: 2.0) where !art {
                line(lcd.minX, y, lcd.maxX, y, NSColor(0xb1d1ff).withAlphaComponent(0.11), 0.5)
            }
            let remaining = app.prefs.remaining && app.duration > 0
            let time = remaining ? app.duration - app.elapsed : app.elapsed
            let clock = TickerLine((remaining ? "-" : "") + clockText(time), shaded: true, role: .display)
            let timer = R(lcd.minX, lcd.minY, min(lcd.width, max(46, clock.width + 6)), lcd.height)
            NSBezierPath(rect: timer).clipped {
                clock.draw(x: timer.midX - clock.width / 2, midY: timer.midY, ink: .lcdInk)
            }
            hit("time", timer)
            var end = lcd.maxX - 3
            if shadeWidth > 573 {
                let analyzer = R(end - 54, 4.5, 54, 13)
                drawScope(analyzer)
                hit("visual", analyzer)
                end -= 59
            }
            if shadeWidth > 433 && end - timer.maxX > 6 {
                let title = R(timer.maxX + 2, lcd.minY, end - timer.maxX - 2, lcd.height)
                ticker(title)
                hit("info", title)
            }
        }
        if app.duration > 0 {
            let travel = seekTravel
            let center = travel.lowerBound + seekFraction * (travel.upperBound - travel.lowerBound)
            groove(R(r.minX + 2, 18.5, r.width - 4, 4.75), "seek", fillTo: center)
            thumb(R(center - 9, 17.75, 18, 6), "seek", down: pressed == "seek")
            hit("seek", R(r.minX, 17, r.width, 8))
        }
    }
}
