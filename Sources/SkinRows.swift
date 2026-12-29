import AppKit

struct SkinMenuStyle {
    var row: CGFloat = 21.5
    var separator: CGFloat = 8.5
    var edge: CGFloat = 3.5
    var text: CGFloat = 23
    var width: CGFloat = 146.5
}

struct SkinRow {
    enum Kind: String, CaseIterable {
        case playlist, player, library, sidebar, browser, dialog, suggestion, themes
        static let layouts: Set<Kind> = [.playlist, .player, .library]
    }
    let index: Int
    let track: Track
    let selected: Bool
    let playing: Bool
    let hovered: Bool

    static let conditions: Set<String> = ["selected", "current", "hovered", "alternate"]
    static let actions: Set<String> = ["playRow", "enqueueRow", "removeRow", "infoRow", "bookmarkRow"]
    static let parts: Set<String> = ["cover", "stars"]

    func condition(_ name: String) -> Bool? {
        switch name {
        case "selected": return selected
        case "current": return playing
        case "hovered": return hovered
        case "alternate": return index % 2 == 1
        default: return nil
        }
    }
    var names: (artist: String, title: String) {
        guard let dash = track.title.range(of: " - ") else {
            return (app.catalog.artist(track), track.title)
        }
        return (String(track.title[..<dash.lowerBound]), String(track.title[dash.upperBound...]))
    }
    var duration: Double? { app.catalog.duration(track) ?? (playing && app.duration > 0 ? app.duration : nil) }
    func text(_ name: Substring) -> String? {
        let tags = app.catalog.tags(track)
        switch name {
        case "title": return names.title
        case "artist": return names.artist
        case "song": return track.title
        case "album": return tags[.album]
        case "year": return tags[.year]
        case "genre": return tags[.genre]
        case "number": return String(index + 1)
        case "duration": return duration.map(trackTime) ?? ""
        case "plays": return app.prefs.counts[track.location].map { String($0) } ?? "0"
        case "location": return track.location
        default: return nil
        }
    }
    var state: SkinTheme.State {
        var result: SkinTheme.State = ["index": index, "rating": app.catalog.rating(track)]
        for name in ["title", "artist", "song", "album", "year", "genre", "duration"] {
            result[name] = text(name[...]) ?? ""
        }
        result["seconds"] = duration.flatMap { $0.isFinite ? $0 : nil } ?? 0
        result["cover"] = app.catalog.art(track) != nil
        return result
    }
}

extension Surface {
    var subject: Track? { row?.track ?? (self as? Notifier.Card)?.track ?? app.current }

    func paintSong(
        _ kind: SkinRow.Kind, _ r: R, _ song: SkinRow, more: @autoclosure () -> SkinTheme.State = [:]
    ) -> Bool {
        let theme = SkinTheme.current
        let face = theme.paint(
            "row", kind.rawValue, in: r, hot: song.hovered, selected: song.selected, playing: song.playing,
            alternate: song.index % 2 == 1, colors: [.list, .listInk, .playing, .selection, .selectedInk],
            ink: .rowInk(selected: song.selected, playing: song.playing), track: song.track,
            state: song.state.merging(more()) { $1 })
        if face == .none && song.selected { fill(r, .selectedFace) }
        guard let plan = theme.rows[kind] else { return face == .own && theme.isScripted("row", kind.rawValue) }
        row = song
        defer { row = nil }
        NSBezierPath(rect: r).clipped {
            for part in plan.fitted(to: r.size, open: false, changes: [:]).parts {
                var part = part
                part.frame = part.frame.offsetBy(dx: r.minX, dy: r.minY)
                paintPart(part)
            }
        }
        return true
    }
    func isHovering(_ id: String, _ index: Int) -> Bool { hover == id || hover.hasPrefix("item:\(index):") }

    func paintLine(
        _ kind: SkinRow.Kind, _ r: R, _ text: String, on: Bool = false, hot: Bool = false, down: Bool = false,
        playing: Bool = false, index: Int = 0, more: SkinTheme.State = [:], _ standard: () -> Void
    ) -> Bool {
        let theme = SkinTheme.current
        let face = theme.paint(
            "row", kind.rawValue, in: r, down: down, hot: hot, selected: on, playing: playing,
            alternate: index % 2 == 1, colors: [.list, .listInk, .playing, .selection, .selectedInk],
            ink: .rowInk(selected: on, playing: playing),
            state: more.merging(["text": text, "index": index]) { $1 })
        if face == .none { standard() }
        return face == .own && theme.isScripted("row", kind.rawValue)
    }

    func stars(_ r: R, _ rating: Int, _ ink: NSColor, hitting id: String) {
        let step = r.width / 5
        for n in 1...5 {
            let area = R(r.minX + CGFloat(n - 1) * step, r.minY, step, r.height)
            star(P(x: area.midX, y: area.midY), min(step, r.height) * 0.4, on: n <= rating, ink, dim: 0.26)
            hit("\(id)\(n)", area)
        }
    }

    func clickItem(_ id: String) {
        let pieces = id.split(separator: ":", maxSplits: 2).map(String.init)
        guard pieces.count == 3, let index = Int(pieces[1]) else { return }
        let library = self as? LibraryView
        let list = library ?? app.playlist
        guard list.rows.indices.contains(index) else { return }
        let track = list.rows[index]
        if pieces[2].hasPrefix("stars:"), let stars = Int(pieces[2].dropFirst(6)) {
            app.catalog.rate([track], app.catalog.rating(track) == stars ? 0 : stars)
            return
        }
        let kind: SkinRow.Kind = library == nil ? .player : list.isQueue ? .playlist : .library
        guard let action = SkinTheme.current.rows[kind]?.part(pieces[2])?.action else { return }
        list.selected = IndexSet(integer: index)
        list.anchor = index
        switch action {
        case "playRow":
            if list.isQueue { app.prepareTransport() }
            list.perform("playSelection")
        case "enqueueRow": list.perform("enqueue")
        case "removeRow": list.perform("remove")
        case "bookmarkRow": list.perform("bookmark")
        case "infoRow": app.showInfo([track])
        default: app.skinAction(action, from: self)
        }
        app.refresh()
    }
}

func star(_ center: P, _ radius: CGFloat, on: Bool, _ ink: NSColor, dim: CGFloat) {
    let r = R(center.x - radius - 1, center.y - radius - 1, 2 * radius + 2, 2 * radius + 2)
    let color = ink.withAlphaComponent(on ? 1 : dim)
    let art = SkinTheme.current.paint("star", in: r, on: on, ink: ink)
    if SkinTheme.current.keepsStandard(art, "star") { starPath(center, radius).paint(color) }
}
