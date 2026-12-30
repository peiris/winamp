import AppKit

extension PlayerView {
    // The skin fits a timer first, then a ticker, then the analyzer as the user widens the strip.
    private var shadeWidth: CGFloat { (window as? AmpWindow)?.logicalSize.width ?? w }
    var shadeDisplay: R { shadeWidth > 495 ? R(359, 2.5, w - 427, 26.5) : .zero }

    func paintShade() {
        let art = SkinTheme.current.paint("windowshade", "player", in: content, colors: [.body]) != .none
        if !art {
            let body = rounded(content.insetBy(dx: 0.5, dy: 0.5), corner(8.5))
            body.metal([0xf7f9ff, 0xdce0e9, 0x969fb1, 0x5a6374, 0x788396])
            paintShadeShelf()
            Hardware.casing.draw(content, radius: corner(9.1))
            body.edge(NSColor(0x121725), 1)
        }
        hit("drag", content)
        windowKey("system", R(6.5, 4.0, 14.5, 13))
        for (i, id) in commands.enumerated() {
            let outer = i == 0 || i == 4
            let x: CGFloat = [43, 69.0, 95.5, 122.0, 147.5][i]
            let size: CGFloat = outer ? 19 : 23.5
            let key = R(x - size / 2, 15.0 - size / 2, size, size)
            let active =
                (id == "play" && app.status == .playing) || (id == "pause" && app.status == .paused)
                || (id == "stop" && app.status == .stopped)
            let art = metalKey(
                key, id, as: "transport", down: pressed == id, on: active, hot: hover == id)
            if art != .own {
                transportGlyph(
                    id, center: P(x: x, y: pressed == id ? 15.5 : 14.9), compact: true, active: active,
                    down: pressed == id, hot: hover == id)
            }
            hit(id, R(29.5 + CGFloat(i) * 26.5, 1, 26.5, 27.5))
        }
        paintVolume()
        paintLinks()
        tickerOverflows = false
        if !shadeDisplay.isEmpty { paintShadeDisplay(shadeDisplay) }

        // The original resize ridges stand between the LCD and window controls.
        let x = w - 63.5
        if !art {
            ornament("grip", in: R(x - 1, 6, 10, 18), colors: [.body]) {
                for i in 0..<4 {
                    let offset = CGFloat(i) * 2.5
                    line(x + offset, 7 + offset, x + offset, 23 - offset, .shine(), 1)
                    line(x + offset - 0.6, 6.5 + offset, x + offset - 0.6, 22.0 - offset, NSColor(0x3c455b), 0.9)
                }
            }
        }
        hit("resize", R(w - 67, 1, 15.5, 27.5))
        hit("resize", R(w - 18, 20.5, 18, 9.5))
        windowKey("minimize", R(w - 50.0, 4.0, 14.5, 13))
        windowKey("shade", R(w - 35.5, 4.0, 14.5, 13))
        windowKey("quit", R(w - 21.0, 4.0, 14.5, 13))
    }

    private func paintShadeShelf() {
        guard SkinTheme.current.paint("shelf", in: R(153.5, 6, 207.5, 23), colors: [.shelf]) == .none else { return }
        let shelf = NSBezierPath()
        shelf.move(to: P(x: 153.5, y: 29))
        shelf.curve(to: P(x: 181, y: 6), controlPoint1: P(x: 173, y: 29), controlPoint2: P(x: 164.5, y: 6))
        shelf.line(to: P(x: 336, y: 6))
        shelf.curve(to: P(x: 361, y: 29), controlPoint1: P(x: 353, y: 6), controlPoint2: P(x: 344.5, y: 29))
        shelf.close()
        shelf.edge(NSColor(0x283041).withAlphaComponent(0.42), 2.4)
        shelf.metal([0xffffff, 0xe5e9f1, 0xc5ccdb, 0xb7bfce, 0xe1e5ef, 0xf0f3fa], .shelf)
        shelf.edge(NSColor(0x404959), 0.8)
    }

    private func paintShadeDisplay(_ r: R) {
        let lcd = R(r.minX + 3.5, 5, r.width - 7, 17)
        let screen = rounded(lcd, 3.85)
        let frame = lcd.insetBy(dx: -2.15, dy: -2.15)
        let art =
            SkinTheme.current.paint("miniDisplay", "windowshade", in: frame, colors: [.display, .digits]) != .none
        if !art {
            Hardware.socket.draw(frame, radius: 6)
            screen.metal([0x152a54, 0x335594, 0x1a366a, 0x0c214c], .display)
            screen.edge(NSColor(0x071431), 0.8)
        }
        screen.clipped {
            for y in stride(from: 6.5, through: 19, by: 2.5) where !art {
                line(lcd.minX, y, lcd.maxX, y, NSColor(0xb1d1ff).withAlphaComponent(0.11), 0.5)
            }
            let remaining = app.prefs.remaining && app.duration > 0
            let time = remaining ? app.duration - app.elapsed : app.elapsed
            let clock = TickerLine((remaining ? "-" : "") + clockText(time), shaded: true, role: .display)
            let timer = R(lcd.minX, lcd.minY, min(lcd.width, max(55, clock.width + 7)), lcd.height)
            NSBezierPath(rect: timer).clipped {
                ornament("clock", in: timer, colors: [.digits], state: ["text": clock.title, "seconds": app.elapsed]) {
                    clock.draw(x: timer.midX - clock.width / 2, midY: timer.midY, ink: .lcdInk)
                }
            }
            hit("time", timer)
            var end = lcd.maxX - 3.5
            if shadeWidth > 687 {
                let analyzer = R(end - 65, 5.5, 65, 15.5)
                drawScope(analyzer)
                hit("visual", analyzer)
                end -= 71
            }
            if shadeWidth > 519 && end - timer.maxX > 6 {
                let title = R(timer.maxX + 2.5, lcd.minY, end - timer.maxX - 2.5, lcd.height)
                ticker(title)
                hit("info", title)
            }
        }
        if app.duration > 0 {
            let travel = seekTravel
            let center = travel.lowerBound + seekFraction * (travel.upperBound - travel.lowerBound)
            groove(R(r.minX + 2.5, 22.0, r.width - 5, 5.7), "seek", fillTo: center)
            thumb(R(center - 11, 21.3, 21.5, 7), "seek", down: pressed == "seek")
            hit("seek", R(r.minX, 20.5, r.width, 9.5))
        }
    }
}
