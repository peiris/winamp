import AppKit

// Values and conditions that skins can show or follow.
extension App {
    func skinValue(_ name: String) -> Double {
        func average(_ range: Range<Int>) -> Double {
            Double(spectrum.levels[range].reduce(0, +)) / Double(range.count)
        }
        switch name {
        case "volume": return Double(prefs.volume) / 100
        case "seek": return Double(player.seekFraction)
        case "balance": return (prefs.balance + 1) / 2
        case "offcenter": return abs(prefs.balance)
        case "band": return Surface.painting?.bandValue ?? 0.5
        case "bass": return Double(spectrum.levels[0..<5].max() ?? 0)
        case "mid": return average(5..<13)
        case "treble": return average(13..<20)
        case "level": return min(1, average(0..<20) * 1.6)
        default: return 0
        }
    }
    func skinCondition(_ name: String, in view: Surface) -> Bool {
        if name.hasPrefix("!") { return !skinCondition(String(name.dropFirst()), in: view) }
        if let value = view.row?.condition(name) { return value }
        let mono = deck?.channels == 1
        switch name {
        case "playing": return status == .playing
        case "paused": return status == .paused
        case "stopped": return status == .stopped
        case "loading": return status == .loading
        case "stereo": return status != .stopped && !mono
        case "mono": return status != .stopped && mono
        case "shuffle": return prefs.queue.shuffle
        case "repeat": return prefs.queue.loop > 0
        case "repeatOne": return prefs.queue.loop == 2
        case "muted": return prefs.muted
        case "appleMusic": return appleMusic.isStreaming
        case "hasVideo": return pictures.hasPictures
        case "lyrics": return lyrics.isOn
        case "hasLyrics": return lyrics.showing
        case "eq": return prefs.eq
        case "autoEQ": return prefs.autoEQ
        case "drawer": return prefs.showEQ
        case "video": return video.isVisible
        case "playlist": return list.isVisible
        case "library": return lib.isVisible
        case "remaining": return prefs.remaining
        case "onTop": return prefs.onTop
        case "active": return view.window?.isKeyWindow ?? (view === player)
        default: return false
        }
    }
    // "Artist - Title" is how tracks are named throughout the player.
    var nowPlaying: String? {
        guard let current else { return nil }
        return onAir.map { $0 + " (" + current.title + ")" } ?? current.title
    }
    var artistAndTitle: (String, String) {
        let name = onAir ?? current?.title ?? ""
        guard let dash = name.range(of: " - ") else { return ("", name) }
        return (String(name[..<dash.lowerBound]), String(name[dash.upperBound...]))
    }
    func skinText(_ template: String) -> String {
        guard template.contains("{") else { return template }
        return template.replacing(/\{([A-Za-z]+)\}/) { match in
            let audio = usingHLS ? nil : source
            if let text = Surface.painting?.row?.text(match.output.1) { return text }
            switch match.output.1 {
            case "title": return artistAndTitle.1
            case "artist": return artistAndTitle.0
            case "song": return nowPlaying ?? ""
            case "album": return current.map { catalog.tags($0)[.album] } ?? ""
            case "year": return current.map { catalog.tags($0)[.year] } ?? ""
            case "genre": return current.map { catalog.tags($0)[.genre] } ?? ""
            case "elapsed": return clockText(elapsed)
            case "remaining": return clockText(max(0, duration - elapsed))
            case "duration": return duration > 0 ? trackTime(duration) : ""
            case "kbps":
                return (deck.map { $0.kbps } ?? audio?.kbps).map { String($0) } ?? ""
            case "khz":
                return (deck.map { Int($0.rate / 1000) } ?? audio?.sampleRate.map { $0 / 1000 }).map(
                    String.init)
                    ?? ""
            case "volume": return String(prefs.volume)
            case "index": return current == nil ? "0" : String(prefs.queue.index + 1)
            case "count": return String(prefs.queue.tracks.count)
            case "items": return String(library.rows.count)
            case "selected": return trackTime(playlist.selectedTracks.compactMap(\.duration).reduce(0, +))
            case "total":
                let tracks = prefs.queue.tracks
                let total = trackTime(tracks.compactMap(\.duration).reduce(0, +))
                return total + (tracks.contains { $0.duration == nil } ? "+" : "")
            case "message": return messageUntil > Date() ? message : ""
            case "lyric": return lyrics.line()
            case "nextLyric": return lyrics.line(1)
            case "previousLyric": return lyrics.line(-1)
            case "status":
                return ["playing", "paused", "stopped", "loading"].first {
                    skinCondition($0, in: player)
                }?.capitalized ?? ""
            default: return String(match.output.0)
            }
        }
    }
    func skinAction(_ name: String, from view: Surface) {
        guard let id = SkinLayout.actions[name] else { return }
        switch id {
        case "none": break
        case "close": view.window?.performSkinClose()
        case "drawer":
            if player.shaded { player.shaded = false }
            prefs.showEQ.toggle()
            resizeMain()
        case _ where id.hasPrefix("open:") || ["system", "presets", "skins"].contains(id):
            let area = view.hits.last { $0.0 == view.lastPressed }?.1
            var menu =
                ["system": "System", "presets": "Presets", "skins": "Skins"][id] ?? String(id.dropFirst(5))
            if view === library, ["File", "View"].contains(menu) { menu = "Library." + menu }
            popup.open(
                menu, in: view,
                at: P(x: area?.minX ?? 0, y: area?.maxY ?? 0))
        case "shade": action("shade")
        default: action(id, from: view)
        }
    }
    func redrawLayouts() {
        for window in windows {
            if let view = window.contentView as? Surface, view.skinPlan != nil { view.needsDisplay = true }
        }
    }
    // Redraw only what an idle skin changes on its own.
    func refreshSkin() {
        let now = CACurrentMediaTime()
        if status == .playing { playingTime += min(now - refreshedAt, 0.5) }
        refreshedAt = now
        if let id = current?.url, id != skinTrack {
            if skinTrack != nil { playSound("track") }
            skinTrack = id
        }
        let views = NSApp.windows.filter(\.isVisible).compactMap { $0.contentView as? SkinHost }
        script?.tick(views)
        for case let view as Surface in views { view.refreshLive() }
    }
}

extension NSWindow {
    func performSkinClose() {
        switch (contentView as? Surface)?.skinWindow {
        case .player, .windowshade: app.action("quit")
        case .playlist: app.action("pl")
        case .library: app.action("ml")
        case .video, .visualizer: app.action("video")
        default: break
        }
    }
}

extension Surface {
    func isOn(_ id: String) -> Bool {
        let names = [
            "play": "playing", "pause": "paused", "stop": "stopped", "mute": "muted", "eq": "eq",
            "autoEQ": "autoEQ", "video": "video", "repeat": "repeat", "shuffle": "shuffle", "pl": "playlist",
            "ml": "library", "config": "drawer",
        ]
        if id == "shade" { return (self as? PlayerView)?.shaded == true }
        if id == "playPause" { return app.isStarted }
        return names[id].map { app.skinCondition($0, in: self) } ?? false
    }

    func paintLayout(_ layout: SkinLayout) {
        let theme = SkinTheme.current
        let match: ArtMatch
        switch skinWindow {
        case .player: match = theme.paint("player", in: content, colors: [.body])
        case .windowshade: match = theme.paint("windowshade", "player", in: content, colors: [.body])
        default: match = theme.paint("window", skinWindow?.rawValue, in: content, colors: [.body])
        }
        if match == .none, !layout.parts.contains(where: { $0.family == "picture" }) {
            rounded(content.insetBy(dx: 0.5, dy: 0.5), corner(7.4)).clipped {
                caseMetal(content, controlHeight: 41)
            }
        }
        hit("drag", content)
        for part in layout.parts { paintPart(part) }
        if (layout.wide || layout.tall) && !layout.names.contains("resize") {
            hit("resize", R(w - 14, h - 14, 14, 14))
        }
    }

    // Where a part's own motion puts it now.
    private func movement(of part: SkinLayout.Part) -> CGAffineTransform {
        let motion = part.motion
        let time = motion.playing ? app.playingTime : SkinPreview.isRequested ? 0 : CACurrentMediaTime()
        let value = motion.follow.map { CGFloat(app.skinValue($0)) } ?? 0
        func between(_ ends: [CGFloat], _ rest: CGFloat) -> CGFloat {
            ends.count == 2 ? ends[0] + (ends[1] - ends[0]) * value : rest
        }
        var degrees = part.angle + between(motion.turn, 0)
        degrees += CGFloat((time * motion.spin).truncatingRemainder(dividingBy: 360))
        // Pictures and buttons turn by themselves.
        if !["picture", "button"].contains(part.family) || part.pivot != nil { degrees += part.change.turn ?? 0 }
        let size = between(motion.grow, 1) * (part.change.scale ?? 1)
        let r = part.frame
        let pivot = part.pivot.map { P(x: r.minX + $0.x, y: r.minY + $0.y) } ?? P(x: r.midX, y: r.midY)
        let shift = motion.move.count == 2 ? P(x: motion.move[0] * value, y: motion.move[1] * value) : .zero
        guard degrees != 0 || size != 1 || shift != .zero else { return .identity }
        return CGAffineTransform(translationX: pivot.x + shift.x, y: pivot.y + shift.y)
            .rotated(by: degrees * .pi / 180).scaledBy(x: size, y: size).translatedBy(x: -pivot.x, y: -pivot.y)
    }
    private func reach(of part: SkinLayout.Part) -> R {
        let r = part.frame
        let pivot = part.pivot.map { P(x: r.minX + $0.x, y: r.minY + $0.y) } ?? P(x: r.midX, y: r.midY)
        let far = [P(x: r.minX, y: r.minY), P(x: r.maxX, y: r.minY), P(x: r.minX, y: r.maxY), P(x: r.maxX, y: r.maxY)]
            .map { hypot($0.x - pivot.x, $0.y - pivot.y) }.max() ?? 0
        let radius = far * max(1, part.motion.grow.max() ?? 1) * (part.change.scale ?? 1) + 2
        let shift = part.motion.move.map { abs($0) }.max() ?? 0
        return R(pivot.x - radius, pivot.y - radius, 2 * radius, 2 * radius).insetBy(dx: -shift, dy: -shift)
    }
    private func outline(of part: SkinLayout.Part) -> CGPath? {
        let r = part.frame
        if part.shape == "circle" { return CGPath(ellipseIn: r, transform: nil) }
        if let text = part.shape, let path = SkinShape.path(text) {
            var place = CGAffineTransform(translationX: r.minX, y: r.minY)
            return path.copy(using: &place)
        }
        return part.radius.map {
            let corner = min($0, min(r.width, r.height) / 2)
            return CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner, transform: nil)
        }
    }

    func paintPart(_ part: SkinLayout.Part) {
        guard part.when.allSatisfy({ app.skinCondition($0, in: self) }) else { return }
        let opacity = part.change.opacity ?? 1
        guard opacity > 0 else { return }
        let cg = NSGraphicsContext.current?.cgContext
        cg?.saveGState()
        let movement = movement(of: part)
        var part = part
        if part.pivot != nil { part.change.turn = nil }
        let firstHit = hits.count
        if part.motion.spin != 0 || part.motion.follow != nil {
            let area = drawings.placed(reach(of: part))
            animate(area, every: 1.0 / 40, playing: part.motion.playing)
            drawings.area = area
        }
        if !movement.isIdentity { cg?.concatenate(movement) }
        if let outline = outline(of: part) {
            cg?.addPath(outline)
            cg?.clip()
        }
        defer {
            drawings.area = nil
            if row == nil { movements[part.name] = movement.isIdentity ? nil : movement }
            if !movement.isIdentity {
                for i in firstHit..<hits.count { hits[i].1 = hits[i].1.applying(movement) }
            }
        }
        if opacity < 1 {
            cg?.setAlpha(opacity)
            SkinPreview.isLayered = true
            cg?.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        paint(part)
        if opacity < 1 { cg?.endTransparencyLayer() }
        SkinPreview.isLayered = false
        cg?.restoreGState()
    }

    private func paint(_ part: SkinLayout.Part) {
        if let footer = skinWindow.flatMap({ SkinLayout.footers[$0]?[part.name] }) {
            paintFooter(part, footer.id, footer.title)
        } else if let id = SkinLayout.controls[part.name] {
            let close = [
                SkinWindow.playlist: "pl", .library: "ml", .video: "video", .visualizer: "video",
            ]
            paintControl(part, id == "quit" ? skinWindow.flatMap { close[$0] } ?? id : id)
        } else {
            paintDisplay(part)
        }
    }

    private func paintFooter(_ part: SkinLayout.Part, _ id: String, _ title: String) {
        var id = id
        var title = title
        var enabled = true
        var active = false
        if id == "external", (self as? VideoView)?.isYouTube == false { return }
        if let library = self as? LibraryView, !library.isQueue {
            if id == "bookmark" && library.section == "Bookmarks" { (id, title) = ("edit", "Edit") }
            if id == "remove" && library.isDirectory { (id, title) = ("reload", "Reload") }
            if ["playSelection", "enqueue", "bookmark", "edit", "remove"].contains(id) {
                enabled = !library.selected.isEmpty
            }
            if id == "filter" && !library.filter.isEmpty { (title, active) = ("Clear filter", true) }
        }
        if id == "play" && app.status != .paused { (id, title) = ("pause", "Pause") }
        if id == "normalVideo" || id == "doubleVideo" {
            let size = id == "normalVideo" ? VideoView.normalSize : VideoView.doubleSize
            active = (window as? AmpWindow)?.preferredSize == size
        }
        footerKey(id, part.label ?? title, in: part.frame, enabled: enabled, active: active)
    }

    private func paintControl(_ part: SkinLayout.Part, _ id: String) {
        let r = part.frame
        let own = part.own.isEmpty ? nil : part.own
        let down = pressed == id
        let hot = hover == id
        hit(id, r)
        let on = part.on.isEmpty ? isOn(id) : part.on.allSatisfy { app.skinCondition($0, in: self) }
        let model: Hardware =
            switch part.family {
            case "transport": .transport
            case "panelKey": .panelKey
            case "cap": .linkCap
            case "windowKey": .windowKey
            default: .key
            }
        let art = model.draw(
            r, own, as: part.family, down: down, on: on, hot: hot, state: ["text": part.label ?? ""])
        guard art != .own, let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.translateBy(x: r.midX, y: r.midY + (down ? 0.6 : 0))
        let unit = min(r.width, r.height)
        func scale(_ size: CGFloat) { cg.scaleBy(x: unit / size, y: unit / size) }
        switch id {
        case _ where part.label != nil: paintLabel(part, .keyInk, in: r.offsetBy(dx: -r.midX, dy: -r.midY))
        case "previous", "play", "pause", "stop", "playPause", "next":
            scale(35)
            transportGlyph(id, center: .zero, active: on, down: down, hot: hot)
        case "mute":
            scale(21.5)
            speaker(.zero, muted: app.prefs.muted, down: down, hot: hot)
        case "search":
            scale(18)
            icon("search", down: down, hot: hot) { lens(.zero, .keyInk) }
        case "repeat":
            scale(20.5)
            repeatGlyph(
                .zero, on ? NSColor(0x4488e0, .active) : .keyInk, single: app.prefs.queue.loop == 2, on: on,
                down: down, hot: hot)
        case "shuffle":
            scale(20.5)
            shuffleGlyph(.zero, on ? NSColor(0x4488e0, .active) : .keyInk, on: on, down: down, hot: hot)
        case "back", "forward":
            scale(12)
            icon(id, down: down, hot: hot) {
                triangle(
                    .zero, width: 4, height: 6, direction: P(x: id == "back" ? -1 : 1, y: 0), ink: .keyInk)
            }
        default:
            let names = [
                "eq": "ON", "autoEQ": "AUTO", "presets": "PRESETS", "video": "VIDEO", "config": "CONFIG",
                "open": "OPEN", "pl": "PL", "ml": "ML", "system": "MENU", "minimize": "-", "shade": "=",
                "quit": "X", "about": "",
            ]
            let text = part.own == "close" ? "X" : names[id] ?? ""
            let ink: NSColor = part.family == "windowKey" ? .windowKeyInk : .keyInk
            icon(part.own, .zero, unit * 0.8, down: down, on: on, hot: hot, ink: ink) {
                label(
                    text, R(-r.width / 2, -r.height / 2, r.width, r.height), min(8, r.height * 0.6), ink,
                    center: true, bold: true,
                    menuFont: SkinTheme.current.fitted(text, .buttons, min(8, r.height * 0.6), r.width - 3))
            }
        }
    }

    private func ink(_ part: SkinLayout.Part, _ standard: NSColor) -> NSColor {
        part.color.map { NSColor(srgb: $0) } ?? standard
    }
    private func paintLabel(_ part: SkinLayout.Part, _ standard: NSColor, in r: R) {
        guard let text = part.label else { return }
        let size = part.size ?? 9
        if let font = part.font.flatMap({ SkinTheme.current.fonts[$0] }) {
            let line = SkinLine(text, font: font, size: size, height: min(size, r.height))
            line.draw(x: r.midX - line.width / 2, midY: r.midY, ink: ink(part, standard))
        } else {
            label(text, r, min(size, r.height * 0.8), ink(part, standard), center: true, role: .buttons)
        }
    }

    private func paintDisplay(_ part: SkinLayout.Part) {
        let r = part.frame
        switch part.family {
        case "picture":
            SkinTheme.current.paint("picture", part.own, in: r, change: part.change)
        case "button":
            let id = row.map { "item:\($0.index):" + part.name } ?? part.name
            let down = pressed == id
            let on = !part.on.isEmpty && part.on.allSatisfy { app.skinCondition($0, in: self) }
            let face = SkinTheme.current.paint(
                "button", part.own, in: r, down: down, on: on, hot: hover == id, change: part.change,
                track: row?.track, state: ["text": part.label ?? ""])
            if face != .own || !SkinTheme.current.isScripted("button", part.own) {
                paintLabel(part, .keyInk, in: r.offsetBy(dx: 0, dy: down ? 0.7 : 0))
            }
            hit(id, r)
        case "cover": paintCover(subject, r)
        case "video":
            drawVideo(in: r, of: subject)
            animate(placed(r), every: 1.0 / 30, playing: true)
        case "visualizer":
            if let image = app.visuals.picture(part.shader, r.size) { drawPicture(image, in: r) }
            animate(placed(r), every: 1.0 / 40)
        case "stars":
            let ink = ink(part, .rowInk(selected: row?.selected == true, playing: row?.playing == true))
            stars(
                r, subject.map(app.catalog.rating) ?? 0, ink, hitting: row.map { "item:\($0.index):stars:" } ?? "stars:")
        case "text": paintText(part)
        case "canvas":
            mark(part.name, r, [])
            var state = row?.state ?? [:]
            if let row {
                for (key, value) in [("selected", row.selected), ("playing", row.playing), ("hover", row.hovered)] {
                    state[key] = value
                }
            }
            app.script?.paint(part.name, in: r, state: state, track: subject)
            if row == nil { hit(part.name, r) }
        case "seek":
            slide(part, seekShown, fill: true, shown: app.duration > 0)
        case "volume": slide(part, CGFloat(app.prefs.volume) / 100, fill: true)
        case "balance": slide(part, CGFloat(app.prefs.balance + 1) / 2, fill: false)
        case "preamp": band(0, r, part)
        case "band": band(Int(part.own) ?? 0, r, part)
        case "equalizer":
            for i in 0..<10 {
                let column = part.column(i)
                band(i + 1, column, part)
                if part.labels {
                    let hz = Int(Deck.frequencies[i])
                    label(
                        hz >= 1000 ? "\(hz / 1000)K" : "\(hz)",
                        R(column.minX - 2, column.maxY + 1, column.width + 4, 7), min(6, column.width * 0.48),
                        ink(part, NSColor(0xffffff, .scale)), center: true, as: "field")
                }
            }
        case "curve": paintCurve(part)
        case "spectrum":
            func custom(_ mode: String, _ standard: () -> Void) {
                guard app.prefs.visual != 2 else { return }
                ornament("spectrum", in: r, colors: [.spectrum], state: ["mode": mode], standard)
            }
            switch part.style {
            case .fan: custom("fan") { drawFan(r) }
            case .wave: drawScope(r, style: 1, color: part.color)
            case .dots: custom("dots") { drawDots(r) }
            case .bars: drawScope(r, style: 0, color: part.color)
            default: drawScope(r, color: part.color)
            }
            hit("visual", r)
        case "title":
            ticker(r, compact: r.height < 15, ink: part.color.map { NSColor(srgb: $0) }, part: part)
            hit("info", r)
        case "clock": drawClock(in: r, ink: part.color.map { NSColor(srgb: $0) }, part: part)
        case "resize": hit("resize", r)
        case "list":
            if let view = self as? PlayerView { view.paintQueue(part) }
            (self as? LibraryView)?.paintTable()
        case "sidebar": (self as? LibraryView)?.paintSidebar()
        case "search": (self as? LibraryView)?.paintSearch()
        case "screen":
            ornament("screen", in: r) { fill(r, .black) }
        default: break
        }
    }
    private var seekShown: CGFloat { app.player.seekFraction }

    private func slide(_ part: SkinLayout.Part, _ value: CGFloat, fill: Bool, shown: Bool = true) {
        let r = part.frame
        let id = part.name
        let value = part.reverse ? 1 - value : value
        if part.style == .knob {
            let cg = NSGraphicsContext.current?.cgContext
            cg?.saveGState()
            cg?.translateBy(x: r.midX, y: r.midY)
            cg?.rotate(by: (value - 0.5) * 1.5 * .pi)
            cg?.translateBy(x: -r.midX, y: -r.midY)
            if thumb(r, id, down: pressed == id) != .own {
                line(r.midX, r.minY + r.height * 0.12, r.midX, r.minY + r.height * 0.38, .keyInk, 2)
            }
            cg?.restoreGState()
            hit(id, r)
            return
        }
        let cap = part.handle
        let depth = part.track ?? (part.vertical ? r.width : r.height)
        if part.vertical {
            let y = r.maxY - cap.height / 2 - value * (r.height - cap.height)
            let track = R(r.midX - depth / 2, r.minY, depth, r.height)
            Hardware.channel.draw(track, id)
            if shown {
                thumb(
                    R(r.midX - cap.width / 2, y - cap.height / 2, cap.width, cap.height), id,
                    down: pressed == id)
            }
        } else {
            let x = r.minX + cap.width / 2 + value * (r.width - cap.width)
            groove(R(r.minX, r.midY - depth / 2, r.width, depth), id, fillTo: fill && shown && !part.reverse ? x : nil)
            if shown {
                thumb(
                    R(x - cap.width / 2, r.midY - cap.height / 2, cap.width, cap.height), id,
                    down: pressed == id)
            }
        }
        hit(id, r.insetBy(dx: 0, dy: part.vertical ? 0 : -max(2, (cap.height - r.height) / 2)))
    }
    private func band(_ i: Int, _ column: R, _ part: SkinLayout.Part) {
        let id = "band\(i)"
        let cap = part.handle
        bandValue = (app.prefs.gains[i] + 12) / 24
        let width = part.track ?? cap.width
        Hardware.channel.draw(R(column.midX - width / 2, column.minY, width, column.height), "band")
        let y = column.minY + CGFloat(1 - bandValue) * (column.height - cap.height)
        thumb(R(column.midX - cap.width / 2, y, cap.width, cap.height), "band", down: pressed == id)
        hit(id, column)
    }

    private func paintText(_ part: SkinLayout.Part) {
        let text = app.skinText(part.text ?? "")
        shown[part.name] = text
        let r = part.frame
        let color = ink(part, row.map { .rowInk(selected: $0.selected, playing: $0.playing) } ?? NSColor(0xffffff, .digits))
        if row != nil {
            if part.text?.contains("{elapsed}") == true || part.text?.contains("{remaining}") == true {
                animate(r, every: 0.25, playing: true)
            }
        }
        let face = SkinTheme.current.paint(
            "text", part.own, in: r, ink: color, track: row?.track,
            state: ["text": text, "size": Double(part.size ?? 9)])
        guard face != .own else { return }
        let font = part.font.flatMap { SkinTheme.current.fonts[$0] } ?? SkinTheme.current.face(.text)
        let size = part.size ?? 9
        NSBezierPath(rect: r).clipped {
            guard let font else {
                let face = NSFont(name: "ArialMT", size: size) ?? .systemFont(ofSize: size)
                let width = ceil((text as NSString).size(withAttributes: [.font: face]).width)
                let x = offset(width, part)
                label(
                    text, R(x, r.minY, part.scroll ? width + 2 : r.maxX - x, r.height), size, color,
                    menuFont: face)
                return
            }
            let line = SkinLine(text, font: font, size: size, height: r.height)
            line.draw(x: offset(line.width, part), midY: r.midY, ink: color)
        }
    }
    // A line that does not fit moves back and forth when the skin lets it scroll.
    private func offset(_ width: CGFloat, _ part: SkinLayout.Part) -> CGFloat {
        let room = part.frame.width - width
        if room < 0 {
            guard part.scroll else { return part.frame.minX }
            let sample = animate(part.frame, every: 1.0 / 30)
            let time = SkinPreview.isRequested ? 0 : sample.time
            let share = abs((time * 20 / Double(-room)).truncatingRemainder(dividingBy: 2) - 1)
            return part.frame.minX + room * CGFloat(1 - share)
        }
        switch part.align {
        case .center: return part.frame.minX + room / 2
        case .right: return part.frame.minX + room
        default: return part.frame.minX
        }
    }

    private func paintCurve(_ part: SkinLayout.Part) {
        let r = part.frame
        let gains = app.prefs.gains.dropFirst().map { $0 / 12 }
        let art = SkinTheme.current.paint("curve", in: r, colors: [.spectrum], state: ["gains": gains])
        guard SkinTheme.current.keepsStandard(art, "curve") else { return }
        let path = NSBezierPath()
        let points = (0..<10).map { i in
            P(
                x: r.minX + 1 + CGFloat(i) * (r.width - 2) / 9,
                y: r.midY - CGFloat(app.prefs.gains[i + 1]) / 12 * (r.height / 2 - 1))
        }
        path.move(to: points[0])
        for (a, b) in zip(points, points.dropFirst()) {
            let middle = (a.x + b.x) / 2
            path.curve(to: b, controlPoint1: P(x: middle, y: a.y), controlPoint2: P(x: middle, y: b.y))
        }
        path.edge(ink(part, NSColor(0xffffff, .spectrum)), max(1, r.height / 20))
    }

    private func spectrumRamp() -> NSGradient {
        let theme = SkinTheme.current
        let colors = theme.meter.isEmpty ? [theme.rgb(0xffffff, .spectrum)] : theme.meter
        return NSGradient(colors: (colors.count > 1 ? colors : colors + colors).map { NSColor(srgb: $0) })!
    }
    private func drawDots(_ r: R) {
        mark(nil, r, [.spectrum])
        guard app.prefs.visual != 2 else { return }
        let ramp = spectrumRamp()
        let step = r.width / CGFloat(Spectrum.bands)
        let rows = max(3, Int(min(64, r.height / step)))
        for column in 0..<Spectrum.bands {
            let level = CGFloat(app.spectrum.levels[column]) * CGFloat(rows)
            for row in 0..<rows where CGFloat(row) < level {
                let size = step * 0.72
                NSBezierPath(
                    ovalIn: R(
                        r.minX + (CGFloat(column) + 0.5) * step - size / 2,
                        r.maxY - (CGFloat(row) + 0.5) * r.height / CGFloat(rows) - size / 2, size, size)
                ).paint(ramp.interpolatedColor(atLocation: 1 - CGFloat(row) / CGFloat(rows - 1)))
            }
        }
    }
    private func drawFan(_ r: R) {
        mark(nil, r, [.spectrum])
        guard app.prefs.visual != 2 else { return }
        if app.prefs.visual == 1 {
            drawScope(r)
            return
        }
        let ramp = spectrumRamp()
        let count = 34
        NSBezierPath(rect: r).clipped {
            for row in 0..<2 {
                for i in 0..<count {
                    let t = CGFloat(i) / CGFloat(count - 1)
                    let spread = abs(2 * t - 1)
                    let position = Double(spread) * Double(Spectrum.bands - 1)
                    let low = Int(position)
                    let high = min(Spectrum.bands - 1, low + 1)
                    let levels = row == 0 ? app.spectrum.peaks : app.spectrum.levels
                    let mix = Float(position - Double(low))
                    let level = CGFloat(levels[low] * (1 - mix) + levels[high] * mix)
                    guard level > 0.02 else { continue }
                    let angle = (2 * t - 1) * 0.72
                    let length = level * r.height * (row == 0 ? 0.62 : 0.4)
                    let start = P(
                        x: r.minX + r.width * (0.14 + 0.72 * t),
                        y: r.maxY - r.height * (row == 0 ? 0.24 : 0.05) - spread * spread * r.height * 0.1)
                    let hue = row == 0 ? 0.25 + 0.6 * t : t < 0.5 ? 0.3 * t : 0.7 + 0.3 * t
                    let color = ramp.interpolatedColor(atLocation: min(1, max(0, hue)))
                    line(
                        start.x, start.y, start.x + sin(angle) * length, start.y - cos(angle) * length,
                        color.withAlphaComponent(row == 0 ? 0.95 : 0.8), 1)
                }
            }
        }
    }

    // Returns false when the press belongs to something other than a slider.
    func dragPart(_ p: P, _ event: NSEvent) -> Bool {
        guard let layout = skinLayout else { return false }
        let reset = event.clickCount == 2
        if pressed.hasPrefix("band"), let i = Int(pressed.dropFirst(4)) {
            guard let part = layout.part("band.\(i)") ?? layout.part(i == 0 ? "preamp" : "equalizer") else {
                return false
            }
            app.player.setGain(i, reset ? 0 : part.gain(at: p))
            return true
        }
        guard ["volume", "seek", "balance"].contains(pressed), let part = layout.part(pressed) else {
            return false
        }
        var value = part.fraction(at: p)
        if part.style == .knob {
            let last = knob ?? (p, CGFloat(app.skinValue(pressed)))
            value = min(1, max(0, last.1 + part.turn(from: last.0, to: p)))
            knob = (p, value)
        }
        switch pressed {
        case "volume": app.changeVolume(Int((value * 100).rounded()))
        case "balance": app.player.setBalance(reset ? 0 : Double(value) * 2 - 1)
        default:
            guard app.duration > 0 else { return true }
            app.player.slider = Double(value)
            app.flash("Seek to " + clockText(Double(value) * app.duration))
        }
        needsDisplay = true
        return true
    }

    func animate(_ rect: R, _ art: SkinArt, _ sample: Sample) -> Sample {
        let reach =
            (art.motion.move.map { abs($0) }.max() ?? 0)
            + max(rect.width, rect.height)
            * max(
                art.motion.spin != 0 || !art.motion.turn.isEmpty ? 0.22 : 0, (art.motion.grow.max() ?? 1) - 1)
        return animate(
            rect.insetBy(dx: -reach - 1, dy: -reach - 1), every: art.interval,
            playing: art.motion.playing || art.motion.followsSound, sample: sample, art: art)
    }
}

extension PlayerView {
    var queueBar: LibraryScrollBar? {
        guard let part = skinLayout?.part("list") else { return nil }
        let r = part.frame
        return LibraryScrollBar(
            viewport: R(r.minX, r.minY, r.width - part.bar, r.height), page: CGFloat(part.page),
            maximum: CGFloat(max(0, app.prefs.queue.tracks.count - part.page)),
            position: CGFloat(queueOffset), width: part.bar, arrows: part.arrows)
    }
    func scrollQueue(to row: CGFloat) {
        guard let bar = queueBar else { return }
        queueOffset = Int(min(bar.maximum, max(0, row)).rounded())
        needsDisplay = true
    }

    func paintQueue(_ part: SkinLayout.Part) {
        let tracks = app.prefs.queue.tracks
        let current = app.prefs.queue.index
        if queueCurrent != current {
            queueCurrent = current
            queueOffset = min(current, max(queueOffset, current - part.page + 1))
        }
        queueOffset = min(max(0, tracks.count - part.page), queueOffset)
        guard let bar = queueBar else { return }
        let area = bar.viewport
        paintLayoutList(area, "player")
        let size = min(11, part.row * 0.76)
        let font = skinFont(.list, "ArialMT", size)
        NSBezierPath(rect: area).clipped {
            if tracks.isEmpty {
                label(
                    "Drop music here", area, size, .rowInk(selected: false), center: true, role: .list, as: "empty")
            }
            for i in queueOffset..<max(queueOffset, min(tracks.count, queueOffset + part.page)) {
                let row = R(
                    area.minX, area.minY + CGFloat(i - queueOffset) * part.row, area.width, part.row)
                let selected = app.playlist.selected.contains(i)
                hit("queue:\(i)", row)
                if paintSong(
                    .player, row,
                    SkinRow(
                        index: i, track: tracks[i], selected: selected, playing: i == current,
                        hovered: isHovering("queue:\(i)", i)))
                { continue }
                let ink = NSColor.rowInk(selected: selected, playing: i == current)
                var end = row.maxX - 3
                if let time = tracks[i].duration {
                    let text = trackTime(time)
                    let width = ceil((text as NSString).size(withAttributes: [.font: font]).width)
                    end -= width
                    label(text, R(end, row.minY, width + 1, row.height), size, ink, menuFont: font)
                }
                label(
                    tracks[i].title, R(row.minX + 3, row.minY, end - row.minX - 6, row.height), size, ink,
                    menuFont: font)
            }
        }
        bar.draw(in: self)
    }
}

extension Surface {
    // Songs without a video show their cover.
    func drawVideo(in r: R, of track: Track?, radius: CGFloat = 0) {
        if let image = app.pictures.picture() {
            drawPicture(image, in: r, radius: radius)
        } else if let image = track.flatMap(app.catalog.art)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            drawPicture(image, in: r, radius: radius)
        }
    }

    func paintCover(_ track: Track?, _ r: R) {
        guard let track else {
            ornament("cover", "empty", in: r, colors: [.display, .digits]) {}
            return
        }
        paintArt(track, r)
    }

    // A drawn window already shows its own list background.
    func paintLayoutList(_ area: R, _ id: String) {
        let art = ["player": "player", "library": "window.library", "playlist": "window.playlist"]
        let window = skinWindow.flatMap { art[$0.rawValue] } ?? ""
        if skinLayout != nil && SkinTheme.current.hasArt(for: window)
            && !SkinTheme.current.hasArt(for: "list") && !SkinTheme.current.hasArt(for: "list." + id)
        {
            mark("list", area, [.list, .listInk, .playing, .selection, .selectedInk])
        } else {
            paintList(area, id)
        }
    }
}
