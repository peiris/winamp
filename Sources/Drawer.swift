import AppKit

extension PlayerView {
    var eqLeft: CGFloat { (w - 320) / 2 }
    var eqZero: CGFloat { 204 }
    var balanceCenter: CGFloat { eqLeft + 39 }

    func paintConfig() {
        let frame = R(8.5, 150, w - 17, 128.5)
        let art = SkinTheme.current.paint("drawer", in: frame, colors: [.body]) != .none
        let outer = rounded(frame, corner(7.2))
        if !art {
            outer.clipped { caseMetal(outer.bounds, controlHeight: 32) }
            outer.edge(NSColor(0x181f2c), 0.95)
            Hardware.casing.draw(R(8.8, 150, w - 17.6, 128.3), radius: corner(7.2))
        }
        let panel = rounded(R(eqLeft - 3, 150, 326, 110), 7)
        let inner = SkinTheme.current.paint("drawerPanel", in: panel.bounds, colors: [.body, .text])
        if !art && inner == .none {
            Hardware.socket.draw(R(eqLeft - 5, 150, 330, 112.3), radius: 9)
            panel.metal([0xbac3d5, 0xf8f9fc, 0xe3e7f0, 0xc7ceda, 0xf1f4f8])
            panel.edge(NSColor(0x444f63), 1)
            rounded(R(eqLeft - 2, 151, 324, 108), 6).edge(NSColor(0xe4e9f6), 0.75)
        }
        var x = eqLeft + 7
        for (i, name) in ["EQUALIZER", "OPTIONS", "COLOR THEMES"].enumerated() {
            let width = CGFloat(name.count * 6 + 24)
            let selected = configTab == i
            let face = SkinTheme.current.paint(
                "tab", in: R(x, 260, width, 14), down: pressed == "tab\(i)", on: selected,
                hot: hover == "tab\(i)", colors: [.body, .text])
            if face == .none {
                let tab = NSBezierPath()
                tab.move(to: P(x: x, y: 260))
                tab.line(to: P(x: x + 6, y: 271.5))
                tab.curve(
                    to: P(x: x + 10, y: 274), controlPoint1: P(x: x + 7, y: 273.6),
                    controlPoint2: P(x: x + 8, y: 274))
                tab.line(to: P(x: x + width - 10, y: 274))
                tab.curve(
                    to: P(x: x + width - 6, y: 271.5), controlPoint1: P(x: x + width - 8, y: 274),
                    controlPoint2: P(x: x + width - 7, y: 273.6))
                tab.line(to: P(x: x + width, y: 260))
                tab.edge(NSColor(0x1a2238).withAlphaComponent(0.35), 2)
                tab.metal(
                    selected ? [0xf1f4f8, 0xfafcff, 0xd2d9e6] : [0x7a8499, 0xc3cbd9, 0xe3e7ee, 0x9da7ba])
                tab.edge(NSColor(0x333c50), 0.9)
                if selected { fill(R(x + 0.45, 259, width - 0.9, 2), NSColor(0xf1f4f8)) }
            }
            let id = "tab\(i)"
            label(
                name, R(x + 4, 260, width - 8, 14), 7.4,
                hover == id ? NSColor(0x144c9c, .text).legible(on: NSColor(0xd2d9e6)) : .caseInk,
                center: true, bold: true)
            hit(id, R(x + 3, 259, width - 6, 15))
            x += width - 0.6
        }
        recess(R(w - 79, 263, 39, 14.5), radius: 7)
        flapKey("config", P(x: w - 59.5, y: 270.5), up: true)
        hit("config", R(w - 80, 263, 41, 15))
        hit("resize", R(w - 22, 255, 14, 19))
        if configTab == 0 { paintEqualizer() } else { paintSettings() }
    }

    private func paintSettings() {
        let settings = app.prefs
        let columns = [eqLeft + 5, eqLeft + 162]
        if configTab == 2 {
            themes.draw(in: self)
            return
        }
        let switches = [
            ("top", "Always on top", settings.onTop),
            ("ticker", "Scroll title", settings.scrollTitle),
            ("hotkeys", "Global hotkeys", settings.globalKeys),
            ("time", "Time remaining", settings.remaining),
        ]
        for (i, entry) in switches.enumerated() {
            let (id, name, on) = entry
            let r = R(columns[i % 2], 165 + CGFloat(i / 2) * 30, 153, 26)
            Hardware.linkTray.draw(r, radius: 9)
            let key = R(r.maxX - 38, r.minY + 5, 33, 16)
            let cy = r.midY + (pressed == id ? 0.5 : 0)
            let ink = NSColor(hover == id ? 0x123e89 : 0x141c31, .text).legible(on: NSColor(0xcbd2df))
            settingSymbol(id, at: P(x: r.minX + 13, y: r.midY), ink: ink)
            label(name, R(r.minX + 22, r.midY - 6.5, 82, 13), 9.5, ink)
            lamp(P(x: key.minX - 7, y: r.midY), on: on)
            hit(id, r)
            let art = metalKey(key, id, down: pressed == id || on, on: on, hot: hover == id)
            guard art != .own else { continue }
            label(
                on ? "ON" : "OFF", R(key.minX, cy - 5.5, key.width, 11), 8,
                on ? NSColor(0x102e73, .keyInk).legible(on: NSColor(0xe9edf5, .key)) : .keyInk, center: true,
                bold: true)
        }
        paintScaling(R(columns[0], 225, 310, 27))
    }

    private func paintScaling(_ r: R) {
        Hardware.linkTray.draw(r, radius: 9)
        let inset = r.insetBy(dx: 5, dy: 4)
        let lcd = R(inset.minX, inset.minY, 60, inset.height)
        footerDisplay(lcd, text: "SCALING")
        let slot = R(lcd.maxX + 4, lcd.minY, inset.maxX - lcd.maxX - 4, lcd.height)
        Hardware.linkSocket.draw(slot, radius: 5.5)
        let bank = slot.insetBy(dx: 1.7, dy: 1.7)
        let step = (bank.width + 1) / CGFloat(Settings.scales.count)
        for (i, percent) in Settings.scalePercentages.enumerated() {
            let id = "scale" + String(i)
            let on = app.prefs.scale == Settings.scales[i]
            let face = R(bank.minX + CGFloat(i) * step, bank.minY, step - 1, bank.height)
            hit(id, face.insetBy(dx: -0.5, dy: -4))
            let art = Hardware.linkCap.draw(
                face, id, radius: 3.5, down: pressed == id || on, on: on, hot: hover == id)
            guard art != .own else { continue }
            let y = face.midY + (pressed == id ? 0.5 : 0)
            lamp(P(x: face.minX + 10, y: y), on: on)
            let ink = NSColor(on || hover == id ? 0x123e89 : 0x10182a, .keyInk).legible(
                on: NSColor(0xe9edf5, .key))
            label(
                String(percent) + "%", R(face.minX + 15, y - 6, face.width - 20, 12), 9, ink, center: true,
                bold: true)
        }
    }

    private func settingSymbol(_ id: String, at p: P, ink: NSColor) {
        let x = p.x
        let y = p.y
        switch id {
        case "top":
            rounded(R(x - 4.5, y - 2, 7, 6), 0.6).edge(ink, 1)
            rounded(R(x - 1.8, y - 4.5, 7, 6), 0.5).paint(ink)
            line(x - 0.6, y - 3, x + 4, y - 3, .shine(), 0.7)
        case "ticker":
            triangle(P(x: x - 3, y: y), width: 3.4, height: 5.3, direction: P(x: -1, y: 0), ink: ink)
            line(x, y - 3.3, x + 5, y - 3.3, ink, 1.2)
            line(x + 2.5, y - 3.3, x + 2.5, y + 3.3, ink, 1.3)
            line(x + 1, y + 3.3, x + 4, y + 3.3, ink, 1.1)
        case "hotkeys":
            rounded(R(x - 5, y - 3.5, 10, 7), 1.1).paint(ink)
            for i in 0..<4 {
                for dy in [-2.3, -0.45] {
                    fill(R(x - 3.7 + 2.1 * CGFloat(i), y + dy, 1.1, 1), .shine())
                }
            }
            fill(R(x - 2.5, y + 1.4, 5, 0.9), .shine())
        default:
            NSBezierPath(ovalIn: R(x - 4.2, y - 4.2, 8.4, 8.4)).edge(ink, 1.05)
            line(x, y - 2.5, x, y, ink, 1)
            line(x, y, x + 2, y + 1, ink, 1)
        }
    }

    private func paintEqualizer() {
        let x = eqLeft
        let slate = NSColor(0x444e61, .text).legible(on: NSColor(0xd2d9e6))
        let base = NSBezierPath()
        base.move(to: P(x: x + 6, y: 216))
        base.curve(
            to: P(x: x + 15, y: 208), controlPoint1: P(x: x + 6, y: 210), controlPoint2: P(x: x + 9, y: 208))
        base.line(to: P(x: x + 66, y: 208))
        base.curve(
            to: P(x: x + 75, y: 217), controlPoint1: P(x: x + 73, y: 208), controlPoint2: P(x: x + 75, y: 210)
        )
        base.line(to: P(x: x + 75, y: 230))
        base.curve(
            to: P(x: x + 90, y: 244), controlPoint1: P(x: x + 75, y: 239), controlPoint2: P(x: x + 80, y: 244)
        )
        base.line(to: P(x: x + 315, y: 244))
        base.line(to: P(x: x + 315, y: 254.5))
        base.line(to: P(x: x + 16, y: 254.5))
        base.curve(
            to: P(x: x + 6, y: 245), controlPoint1: P(x: x + 10, y: 254.5), controlPoint2: P(x: x + 6, y: 251)
        )
        base.close()
        let scaleInk = NSColor(0xffffff, .scale).legible(on: NSColor(0x858fa3), minimum: 3.5)
        base.metal([0x748197, 0x929bad, 0x727e92])
        base.edge(NSColor(0xf8faff), 0.7)
        for (i, text) in ["L", "R"].enumerated() {
            let start = x + 6 + CGFloat(i) * 59
            rounded(R(start, 166, 8.5, 8), 1.4).paint(NSColor(0x707b91))
            label(text, R(start, 165.5, 8.5, 9.5), 6.6, scaleInk, center: true, bold: true)
        }
        for i in -5...5 {
            let dx = balanceCenter + CGFloat(i) * 4.5
            let height = 2.2 + CGFloat(abs(i)) * 0.75
            rounded(R(dx - 1.65, 169.5 - height / 2, 3.3, height), 0.65).paint(slate.withAlphaComponent(0.7))
        }
        groove(R(x + 6, 176, 67, 6), "balance")
        let balance = balanceCenter + app.prefs.balance * 27
        let handle = thumb(R(balance - 8.5, 174, 17, 9.5), "balance", down: pressed == "balance")
        if handle == .none { line(balance, 175, balance, 182, slate, 0.8) }
        hit("balance", R(x + 1, 165, 77, 21))
        recess(R(x + 4, 186, 72, 20), radius: 10)
        let cross = metalKey(
            R(x + 6, 188, 22, 15), "cross", down: pressed == "cross", on: app.prefs.crossfade,
            hot: hover == "cross")
        if cross != .own {
            let cy: CGFloat = pressed == "cross" ? 196.1 : 195.5
            line(x + 10, cy - 1, x + 18, cy - 1, .keyInk, 1)
            polygon([P(x: x + 16, y: cy - 3.6), P(x: x + 19, y: cy - 0.5), P(x: x + 16, y: cy - 0.5)]).paint(
                .keyInk)
            for dx in [13.0, 15.0, 17.0] { rounded(R(x + dx, cy + 0.5, 1, 1), 0.3).paint(.keyInk) }
            line(x + 19, cy + 1, x + 22, cy + 1, .keyInk, 1)
            polygon([P(x: x + 22.5, y: cy + 0.5), P(x: x + 19.5, y: cy + 0.5), P(x: x + 19.5, y: cy + 3.6)])
                .paint(.keyInk)
        }
        lamp(P(x: x + 33, y: 195), on: app.prefs.crossfade)
        hit("cross", R(x + 5, 187, 34, 17))
        rounded(R(x + 41, 188.5, 32, 14.5), 6.5).paint(NSColor(0x101e3a, .display))
        let enabled = app.prefs.crossfade
        label(
            String(app.prefs.fadeSeconds), R(x + 50, 188.5, 14, 14.5), 9,
            NSColor.lcdInk.withAlphaComponent(enabled ? 1 : 0.55), center: true, bold: true)
        for (id, dx, d) in [("fadeDown", 41.0, -1.0), ("fadeUp", 63.0, 1.0)] {
            let r = R(x + dx, 188.4, 10, 14.7)
            let art = metalKey(r, id, down: pressed == id, hot: enabled && hover == id)
            if art != .own {
                triangle(
                    P(x: r.midX, y: r.midY + (pressed == id ? 0.6 : 0)), width: 3.5, height: 5.3,
                    direction: P(x: d, y: 0), ink: .keyInk)
            }
            if enabled {
                hit(id, r.insetBy(dx: -1, dy: -1))
            } else {
                rounded(r, 5).paint(NSColor(0x0b1b36).withAlphaComponent(0.42))
            }
        }
        for (index, entry) in [("eq", "ON", 25.0), ("autoEQ", "AUTO", 37.0), ("presets", "PRESETS", 54.0)]
            .enumerated()
        {
            let (id, text, width) = entry
            let r = R(x + 13, 210 + CGFloat(index) * 14, width, 13.9)
            let on = id == "eq" ? app.prefs.eq : id == "autoEQ" && app.prefs.autoEQ
            let art = metalKey(r, id, down: pressed == id, on: on, hot: hover == id)
            if art != .own {
                label(
                    text, r.offsetBy(dx: 0, dy: pressed == id ? 0.7 : 0), 7.5, .keyInk, center: true,
                    bold: true)
            }
            if index < 2 {
                lamp(P(x: r.maxX + 5.3, y: r.midY), on: on)
            }
            hit(id, R(r.minX - 1, r.minY, r.width + (index < 2 ? 12 : 2), 14))
        }
        for step in -12...12 {
            let y = eqZero - CGFloat(step) * 29 / 12
            let len: CGFloat = step % 6 == 0 ? 4.2 : step % 3 == 0 ? 3 : 1.9
            line(x + 97, y, x + 97 + len, y, slate, 0.75)
            line(x + 131 - len, y, x + 131, y, slate, 0.75)
        }
        for (gain, text, y) in [(12, "+12", 175.0), (0, "0", 204.0), (-12, "−12", 233.0)] {
            let id = "allBands:\(gain)"
            let rect = R(x + 101, y - 5, 26, 10)
            label(
                text + " dB", rect, 6.2, pressed == id || hover == id ? NSColor(0x174eba) : slate,
                center: true, bold: true)
            hit(id, rect)
        }
        line(x + 134, eqZero, x + 311, eqZero, NSColor(0x818ca0), 0.75)
        label("PREAMP", R(x + 77, 244, 55, 10.5), 7, scaleInk, center: true, bold: true)
        for i in 0...10 {
            let cx = x + (i == 0 ? 88.5 : 140.5 + CGFloat(i - 1) * 18)
            if i > 0 {
                let hz = Int(Deck.frequencies[i - 1])
                let name = hz >= 1000 ? "\(hz/1000)K" : "\(hz)"
                line(cx - 9, 244, cx - 9, 254, scaleInk, 0.6)
                label(name, R(cx - 9, 244, 18, 10.5), 6.9, scaleInk, center: true, bold: true)
                if i < 10 {
                    for step in -12...12 {
                        let y = eqZero + CGFloat(step) * 29 / 12
                        line(cx + 8.5, y, cx + 9.5, y, slate, 0.6)
                    }
                }
            }
            let track = R(cx - 5.2, 165, 10.4, 78)
            if Hardware.channel.draw(track, "band") == .none {
                rounded(R(cx - 1.4, 173, 2.8, 62), 1.4).metal([0x080f1c, 0x25344c, 0x737d8e], angle: 0)
            }
            let cy = eqZero - app.prefs.gains[i] * 29 / 12
            let id = "band\(i)"
            thumb(R(cx - 4.65, cy - 9.4, 9.3, 18.8), "band", down: pressed == id)
            hit(id, R(cx - 8.5, 165, 17, 80))
        }
    }
}
