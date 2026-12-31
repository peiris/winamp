import AppKit

extension PlayerView {
    var eqLeft: CGFloat { (w - 384) / 2 }
    var eqZero: CGFloat { 245 }
    var balanceCenter: CGFloat { eqLeft + 47 }

    func paintConfig() {
        let frame = R(10.0, 180, w - 20.5, 154.0)
        let art = SkinTheme.current.paint("drawer", in: frame, colors: [.body]) != .none
        let outer = rounded(frame, corner(8.65))
        if !art {
            outer.clipped { caseMetal(outer.bounds, controlHeight: 38.5) }
            outer.edge(NSColor(0x181f2c), 0.95)
            Hardware.casing.draw(R(10.55, 180, w - 21.1, 153.95), radius: corner(8.65))
        }
        let panel = rounded(R(eqLeft - 3.5, 180, 391, 132), 8.5)
        let inner = SkinTheme.current.paint("drawerPanel", in: panel.bounds, colors: [.body, .text])
        if !art && inner == .none {
            Hardware.socket.draw(R(eqLeft - 6, 180, 396, 134.75), radius: 11)
            panel.metal([0xbac3d5, 0xf8f9fc, 0xe3e7f0, 0xc7ceda, 0xf1f4f8])
            panel.edge(NSColor(0x444f63), 1)
            rounded(R(eqLeft - 2.5, 181, 389, 129.5), 7).edge(NSColor(0xe4e9f6), 0.75)
        }
        var x = eqLeft + 8.5
        let tabs = [("equalizer", "EQUALIZER"), ("options", "OPTIONS"), ("themes", "COLOR THEMES")]
        for (i, (part, name)) in tabs.enumerated() {
            let width = CGFloat(name.count * 7 + 29)
            let selected = configTab == i
            let face = SkinTheme.current.paint(
                "tab", part, in: R(x, 312, width, 17), down: pressed == "tab\(i)", on: selected,
                hot: hover == "tab\(i)", colors: [.body, .text], ink: .caseInk, state: ["text": name])
            if face == .none {
                let tab = NSBezierPath()
                tab.move(to: P(x: x, y: 312))
                tab.line(to: P(x: x + 7, y: 326.0))
                tab.curve(
                    to: P(x: x + 12, y: 329), controlPoint1: P(x: x + 8.5, y: 328.3),
                    controlPoint2: P(x: x + 9.5, y: 329))
                tab.line(to: P(x: x + width - 12, y: 329))
                tab.curve(
                    to: P(x: x + width - 7, y: 326.0), controlPoint1: P(x: x + width - 9.5, y: 329),
                    controlPoint2: P(x: x + width - 8.5, y: 328.3))
                tab.line(to: P(x: x + width, y: 312))
                tab.edge(NSColor(0x1a2238).withAlphaComponent(0.35), 2.4)
                tab.metal(
                    selected ? [0xf1f4f8, 0xfafcff, 0xd2d9e6] : [0x7a8499, 0xc3cbd9, 0xe3e7ee, 0x9da7ba])
                tab.edge(NSColor(0x333c50), 0.9)
                if selected { fill(R(x + 0.45, 311, width - 0.9, 2.5), NSColor(0xf1f4f8)) }
            }
            let id = "tab\(i)"
            if face != .own {
                label(
                    name, R(x + 5, 312, width - 9.5, 17), 8.9,
                    hover == id ? NSColor(0x144c9c, .text).legible(on: NSColor(0xd2d9e6)) : .caseInk,
                    center: true, bold: true)
            }
            hit(id, R(x + 3.5, 311, width - 7, 18))
            x += width - 0.6
        }
        recess(R(w - 95, 315.5, 47, 17.5), radius: 8.5)
        flapKey("config", P(x: w - 71.5, y: 324.5), up: true)
        hit("config", R(w - 96, 315.5, 49, 18))
        hit("resize", R(w - 26.5, 306, 17, 23))
        if configTab == 0 { paintFixed("eq") { paintEqualizer() } } else { paintSettings() }
    }

    private func paintSettings() {
        let settings = app.prefs
        let columns = [eqLeft + 6, eqLeft + 194.5]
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
            let r = R(columns[i % 2], 198 + CGFloat(i / 2) * 36, 183.5, 31)
            Hardware.linkTray.draw(r, radius: 11)
            let key = R(r.maxX - 45.5, r.minY + 6, 39.5, 19)
            let cy = r.midY + (pressed == id ? 0.5 : 0)
            let ink = NSColor(hover == id ? 0x123e89 : 0x141c31, .text).legible(on: NSColor(0xcbd2df))
            let mark = P(x: r.minX + 15.5, y: r.midY)
            icon(id, mark, 14, down: pressed == id, on: on, hot: hover == id, ink: ink) {
                settingSymbol(id, at: mark, ink: ink)
            }
            label(name, R(r.minX + 26.5, r.midY - 8.0, 98.5, 15.5), 11.5, ink, as: id, on: on)
            lamp(P(x: key.minX - 8.5, y: r.midY), on: on)
            hit(id, r)
            let art = metalKey(
                key, id, down: pressed == id, on: on, hot: hover == id, sunk: on, state: ["text": on ? "ON" : "OFF"])
            guard art != .own else { continue }
            label(
                on ? "ON" : "OFF", R(key.minX, cy - 6.5, key.width, 13), 9.5,
                on ? NSColor(0x102e73, .keyInk).legible(on: NSColor(0xe9edf5, .key)) : .keyInk, center: true,
                bold: true)
        }
        paintScaling(R(columns[0], 270, 372, 32.5))
    }

    private func paintScaling(_ r: R) {
        Hardware.linkTray.draw(r, radius: 11)
        let inset = r.insetBy(dx: 6, dy: 5)
        let lcd = R(inset.minX, inset.minY, 72, inset.height)
        footerDisplay(lcd, text: "SCALING", as: "scaling")
        let slot = R(lcd.maxX + 5, lcd.minY, inset.maxX - lcd.maxX - 5, lcd.height)
        Hardware.linkSocket.draw(slot, radius: 6.5)
        let bank = slot.insetBy(dx: 2.05, dy: 2.05)
        let step = (bank.width + 1) / CGFloat(Settings.scales.count)
        for (i, percent) in Settings.scalePercentages.enumerated() {
            let id = "scale" + String(i)
            let on = app.prefs.scale == Settings.scales[i]
            let face = R(bank.minX + CGFloat(i) * step, bank.minY, step - 1, bank.height)
            hit(id, face.insetBy(dx: -0.5, dy: -5))
            let art = Hardware.linkCap.draw(
                face, id, radius: 4.0, down: pressed == id, on: on, hot: hover == id, sunk: on,
                state: ["text": "\(percent)%"])
            guard art != .own else { continue }
            let y = face.midY + (pressed == id ? 0.5 : 0)
            lamp(P(x: face.minX + 12, y: y), on: on)
            let ink = NSColor(on || hover == id ? 0x123e89 : 0x10182a, .keyInk).legible(
                on: NSColor(0xe9edf5, .key))
            label(
                String(percent) + "%", R(face.minX + 18, y - 7, face.width - 24, 14.5), 11, ink, center: true,
                bold: true)
        }
    }

    private func settingSymbol(_ id: String, at p: P, ink: NSColor) {
        let x = p.x
        let y = p.y
        switch id {
        case "top":
            rounded(R(x - 5.4, y - 2.4, 8.4, 7.2), 0.7).edge(ink, 1)
            rounded(R(x - 2.15, y - 5.4, 8.4, 7.2), 0.6).paint(ink)
            line(x - 0.7, y - 3.6, x + 4.8, y - 3.6, .shine(), 0.7)
        case "ticker":
            triangle(P(x: x - 3.6, y: y), width: 4.1, height: 6.35, direction: P(x: -1, y: 0), ink: ink)
            line(x, y - 3.95, x + 6, y - 3.95, ink, 1.45)
            line(x + 3.0, y - 3.95, x + 3.0, y + 3.95, ink, 1.55)
            line(x + 1.2, y + 3.95, x + 4.8, y + 3.95, ink, 1.3)
        case "hotkeys":
            rounded(R(x - 6, y - 4.2, 12, 8.4), 1.3).paint(ink)
            for i in 0..<4 {
                for dy in [-2.75, -0.55] {
                    fill(R(x - 4.45 + 2.5 * CGFloat(i), y + dy, 1.3, 1.2), .shine())
                }
            }
            fill(R(x - 3.0, y + 1.7, 6, 1.1), .shine())
        default:
            NSBezierPath(ovalIn: R(x - 5.05, y - 5.05, 10.1, 10.1)).edge(ink, 1.25)
            line(x, y - 3.0, x, y, ink, 1)
            line(x, y, x + 2.4, y + 1.2, ink, 1)
        }
    }

    private func paintEqualizer() {
        let x = eqLeft
        let slate = NSColor(0x444e61, .text).legible(on: NSColor(0xd2d9e6))
        let base = NSBezierPath()
        base.move(to: P(x: x + 7, y: 259))
        base.curve(
            to: P(x: x + 18, y: 249.5), controlPoint1: P(x: x + 7, y: 252), controlPoint2: P(x: x + 11, y: 249.5))
        base.line(to: P(x: x + 79, y: 249.5))
        base.curve(
            to: P(x: x + 90, y: 260.5), controlPoint1: P(x: x + 87.5, y: 249.5), controlPoint2: P(x: x + 90, y: 252)
        )
        base.line(to: P(x: x + 90, y: 276))
        base.curve(
            to: P(x: x + 108, y: 293), controlPoint1: P(x: x + 90, y: 287), controlPoint2: P(x: x + 96, y: 293)
        )
        base.line(to: P(x: x + 378, y: 293))
        base.line(to: P(x: x + 378, y: 305.5))
        base.line(to: P(x: x + 19, y: 305.5))
        base.curve(
            to: P(x: x + 7, y: 294), controlPoint1: P(x: x + 12, y: 305.5), controlPoint2: P(x: x + 7, y: 301)
        )
        base.close()
        let scaleInk = NSColor(0xffffff, .scale).legible(on: NSColor(0x858fa3), minimum: 3.5)
        let plain =
            SkinTheme.current.paint(
                "equalizer", in: R(x, 195, 384, 114), on: app.prefs.eq, colors: [.body, .text, .scale], ink: slate,
                state: ["bands": Deck.frequencies.map { Double($0) }]) == .none
        if plain {
            base.metal([0x748197, 0x929bad, 0x727e92])
            base.edge(NSColor(0xf8faff), 0.7)
            for (i, text) in ["L", "R"].enumerated() {
                let start = x + 7 + CGFloat(i) * 71
                rounded(R(start, 199, 10.0, 9.5), 1.7).paint(NSColor(0x707b91))
                label(text, R(start, 198.5, 10.0, 11.5), 7.9, scaleInk, center: true, bold: true)
            }
            for i in -5...5 {
                let dx = balanceCenter + CGFloat(i) * 5.5
                let height = 2.65 + CGFloat(abs(i)) * 0.9
                rounded(R(dx - 2.0, 203.5 - height / 2, 3.95, height), 0.65).paint(slate.withAlphaComponent(0.7))
            }
        }
        groove(R(x + 7, 211, 80.5, 7), "balance")
        let balance = balanceCenter + app.prefs.balance * 32.5
        let handle = thumb(R(balance - 10.0, 209, 20.5, 11.5), "balance", down: pressed == "balance")
        if handle == .none { line(balance, 210, balance, 218.5, slate, 0.8) }
        hit("balance", R(x + 1, 198, 92.5, 25))
        recess(R(x + 5, 223, 86.5, 24), radius: 12)
        let cross = metalKey(
            R(x + 7, 225.5, 26.5, 18), "cross", down: pressed == "cross", on: app.prefs.crossfade,
            hot: hover == "cross")
        let cy: CGFloat = pressed == "cross" ? 235.3 : 234.5
        if cross != .own {
            icon(
                "crossfade", P(x: x + 20, y: cy), 14, down: pressed == "cross", on: app.prefs.crossfade,
                hot: hover == "cross"
            ) {
                line(x + 12, cy - 1, x + 21.5, cy - 1, .keyInk, 1)
                polygon([P(x: x + 19, y: cy - 4.3), P(x: x + 23, y: cy - 0.5), P(x: x + 19, y: cy - 0.5)]).paint(
                    .keyInk)
                for dx in [15.5, 18.0, 20.5] { rounded(R(x + dx, cy + 0.5, 1, 1), 0.3).paint(.keyInk) }
                line(x + 23, cy + 1, x + 26.5, cy + 1, .keyInk, 1)
                polygon([P(x: x + 27.0, y: cy + 0.5), P(x: x + 23.5, y: cy + 0.5), P(x: x + 23.5, y: cy + 4.3)])
                    .paint(.keyInk)
            }
        }
        lamp(P(x: x + 39.5, y: 234), on: app.prefs.crossfade)
        hit("cross", R(x + 6, 224.5, 41, 20.5))
        let enabled = app.prefs.crossfade
        let fade = SkinTheme.current.paint(
            "miniDisplay", "fade", in: R(x + 49, 226.0, 38.5, 17.5), on: enabled, colors: [.display, .digits],
            ink: .lcdInk, state: ["text": String(app.prefs.fadeSeconds)])
        if fade == .none { rounded(R(x + 49, 226.0, 38.5, 17.5), 8.0).paint(NSColor(0x101e3a, .display)) }
        if fade != .own {
            label(
                String(app.prefs.fadeSeconds), R(x + 60, 226.0, 17, 17.5), 11,
                NSColor.lcdInk.withAlphaComponent(enabled ? 1 : 0.55), center: true, bold: true)
        }
        for (id, dx, d) in [("fadeDown", 49.0, -1.0), ("fadeUp", 75.5, 1.0)] {
            let r = R(x + dx, 226.1, 12, 17.65)
            let art = metalKey(r, id, down: pressed == id, hot: enabled && hover == id, off: !enabled)
            if art != .own {
                let center = P(x: r.midX, y: r.midY + (pressed == id ? 0.6 : 0))
                icon(id, center, 9, down: pressed == id, hot: enabled && hover == id, off: !enabled) {
                    triangle(center, width: 4.0, height: 6.35, direction: P(x: d, y: 0), ink: .keyInk)
                }
            }
            if enabled {
                hit(id, r.insetBy(dx: -1, dy: -1))
            } else if art == .none {
                rounded(r, 6).paint(NSColor(0x0b1b36).withAlphaComponent(0.42))
            }
        }
        for (index, entry) in [("eq", "ON", 30.0), ("autoEQ", "AUTO", 44.5), ("presets", "PRESETS", 65.0)]
            .enumerated()
        {
            let (id, text, width) = entry
            let r = R(x + 15.5, 252 + CGFloat(index) * 17, width, 16.7)
            let on = id == "eq" ? app.prefs.eq : id == "autoEQ" && app.prefs.autoEQ
            let art = metalKey(r, id, down: pressed == id, on: on, hot: hover == id, state: ["text": text])
            if art != .own {
                label(
                    text, r.offsetBy(dx: 0, dy: pressed == id ? 0.7 : 0), 9.0, .keyInk, center: true,
                    bold: true)
            }
            if index < 2 {
                lamp(P(x: r.maxX + 6.35, y: r.midY), on: on)
            }
            hit(id, R(r.minX - 1, r.minY, r.width + (index < 2 ? 14.5 : 2.5), 17))
        }
        for step in -12...12 where plain {
            let y = eqZero - CGFloat(step) * 35 / 12
            let len: CGFloat = step % 6 == 0 ? 5.05 : step % 3 == 0 ? 3.5 : 2.3
            line(x + 116.5, y, x + 116.5 + len, y, slate, 0.75)
            line(x + 157 - len, y, x + 157, y, slate, 0.75)
        }
        for (gain, text, y) in [(12, "+12", 210.0), (0, "0", 245.0), (-12, "−12", 280.0)] {
            let id = "allBands:\(gain)"
            let rect = R(x + 121, y - 6, 31, 12)
            if plain {
                label(
                    text + " dB", rect, 7.45, pressed == id || hover == id ? NSColor(0x174eba) : slate,
                    center: true, bold: true)
            }
            hit(id, rect)
        }
        if plain {
            line(x + 161, eqZero, x + 373, eqZero, NSColor(0x818ca0), 0.75)
            label("PREAMP", R(x + 92.5, 293, 66, 12.5), 8.5, scaleInk, center: true, bold: true)
        }
        for i in 0...10 {
            let cx = x + (i == 0 ? 106.0 : 168.5 + CGFloat(i - 1) * 21.5)
            bandValue = (app.prefs.gains[i] + 12) / 24
            if i > 0 && plain {
                let hz = Int(Deck.frequencies[i - 1])
                let name = hz >= 1000 ? "\(hz/1000)K" : "\(hz)"
                line(cx - 11, 293, cx - 11, 305, scaleInk, 0.6)
                label(name, R(cx - 11, 293, 21.5, 12.5), 8.3, scaleInk, center: true, bold: true)
                if i < 10 {
                    for step in -12...12 {
                        let y = eqZero + CGFloat(step) * 35 / 12
                        line(cx + 10.0, y, cx + 11.5, y, slate, 0.6)
                    }
                }
            }
            let track = R(cx - 6.25, 198, 12.5, 93.5)
            if Hardware.channel.draw(track, "band") == .none {
                rounded(R(cx - 1.7, 207.5, 3.35, 74.5), 1.7).metal([0x080f1c, 0x25344c, 0x737d8e], angle: 0)
            }
            let cy = eqZero - app.prefs.gains[i] * 35 / 12
            let id = "band\(i)"
            thumb(R(cx - 5.6, cy - 11.3, 11.15, 22.55), "band", down: pressed == id)
            hit(id, R(cx - 10.0, 198, 20.5, 96))
        }
    }
}
