import AppKit

/// Songs from YouTube appear under the playlist's search field while typing. Choosing one adds it to the
/// end of the playlist, and the list stays open for the next.
final class PlaylistSearch {
    private var lookup: Task<Void, Never>?
    private(set) var items: [Track] = []
    private var message = ""
    private var selected = 0
    private var query = ""
    private var chooseFirst = false
    private static let prefix = "result:"
    private static let rowHeight: CGFloat = 21.5

    var isOpen: Bool { !items.isEmpty || !message.isEmpty }

    func index(for id: String) -> Int? {
        guard id.hasPrefix(Self.prefix), let i = Int(id.dropFirst(Self.prefix.count)), items.indices.contains(i)
        else { return nil }
        return i
    }
    func highlight(_ id: String) {
        if let index = index(for: id) { selected = index }
    }

    func dismiss(in view: LibraryView) {
        lookup?.cancel()
        lookup = nil
        query = ""
        chooseFirst = false
        guard isOpen else { return }
        items = []
        message = ""
        view.needsDisplay = true
    }

    func update(in view: LibraryView, wait: Bool = true) {
        let text = view.search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text != query else { return }
        lookup?.cancel()
        chooseFirst = false
        guard !text.isEmpty, Track.link(text) == nil, !text.contains("://") else {
            dismiss(in: view)
            return
        }
        query = text
        if items.isEmpty { message = "Searching YouTube..." }
        view.needsDisplay = true
        lookup = Task { @MainActor [weak self, weak view] in
            if wait { do { try await Task.sleep(for: .milliseconds(250)) } catch { return } }
            async let songs = app.music.search(text, filter: .songs).items
            async let videos = try? app.music.search(text, filter: .videos).items
            do {
                let (songs, videos) = (try await songs, await videos ?? [])
                guard !Task.isCancelled, let self else { return }
                var seen = Set<URL>()
                let films = videos.prefix(max(3, 8 - songs.count))
                self.items = (songs.prefix(8 - films.count) + films).filter { seen.insert($0.url).inserted }
                self.message = self.items.isEmpty ? "No songs found" : ""
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.items = []
                self.message = error.localizedDescription
            }
            guard let self, let view else { return }
            self.selected = 0
            self.lookup = nil
            view.needsDisplay = true
            if self.chooseFirst, !self.items.isEmpty { self.choose(0, in: view) }
            self.chooseFirst = false
        }
    }

    func submit(in view: LibraryView) {
        let text = view.search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let link = Track.link(text) {
            app.add([link], replace: false)
            view.reveal(view.rows.count - 1)
            view.search.stringValue = ""
            dismiss(in: view)
        } else if text.contains("://") {
            app.flash("Invalid media URL", seconds: 4)
        } else if !text.isEmpty {
            update(in: view, wait: false)
            if lookup != nil { chooseFirst = true } else if !items.isEmpty { choose(selected, in: view) }
        }
    }

    private func place(of track: Track) -> Int? {
        app.prefs.queue.tracks.lastIndex { $0.url == track.url }
    }
    func choose(_ index: Int, in view: LibraryView, play: Bool = false) {
        guard items.indices.contains(index) else { return }
        selected = index
        let track = items[index]
        if place(of: track) == nil {
            app.add([track], replace: false)
            view.reveal(view.rows.count - 1)
        }
        if play, let place = place(of: track) { app.playAt(place) }
        view.needsDisplay = true
    }

    func handle(_ selector: Selector, in view: LibraryView) -> Bool {
        switch selector {
        case #selector(NSResponder.cancelOperation(_:)):
            if isOpen { dismiss(in: view) } else { view.window?.makeFirstResponder(view) }
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            guard !items.isEmpty else {
                update(in: view, wait: false)
                return true
            }
            selected = (selected + (selector == #selector(NSResponder.moveDown(_:)) ? 1 : -1) + items.count) % items.count
            view.hover = ""
            view.needsDisplay = true
        case #selector(NSResponder.insertNewline(_:)): submit(in: view)
        default: return false
        }
        return true
    }

    func draw(in view: LibraryView) {
        guard isOpen else { return }
        let bar = view.searchBar
        let room = Int((view.listBottom - bar.bounds.maxY - 6) / Self.rowHeight)
        let count = min(max(1, items.count), max(1, room))
        let panel = R(
            view.left - 2.5, bar.bounds.maxY - 1, bar.bounds.maxX - view.left + 2.5,
            CGFloat(count) * Self.rowHeight + 6)
        let interior = panel.insetBy(dx: 2.5, dy: 2.5)
        paintPopup(panel)
        view.hit("results", panel)
        if items.isEmpty {
            label(
                message, interior.insetBy(dx: 9, dy: 0), 13, .rowInk(selected: false), menuFont: view.search.font,
                as: "message")
            return
        }
        let font = view.search.font ?? .systemFont(ofSize: 13)
        for i in 0..<count {
            let track = items[i], id = Self.prefix + String(i)
            let row = R(interior.minX, interior.minY + 0.5 + CGFloat(i) * Self.rowHeight, interior.width, Self.rowHeight)
            let highlighted = selected == i || view.pressed == id
            view.hit(id, row)
            let added = place(of: track) != nil
            let done = view.paintLine(
                .suggestion, row, track.title, on: highlighted, down: view.pressed == id, index: i,
                more: ["duration": track.duration.map(trackTime) ?? "", "added": added, "video": track.video == true]
            ) {
                guard highlighted else { return }
                gradient(row, 0x7497d4, view.pressed == id ? 0x355d9b : 0x5176b7, .selection)
                line(row.minX + 1, row.minY + 0.4, row.maxX - 1, row.minY + 0.4, NSColor(0xaac5ef), 0.6)
            }
            if done { continue }
            let ink = NSColor.rowInk(selected: highlighted)
            let x = row.minX + 13, y = row.midY
            icon(added ? "added" : "add", P(x: x, y: y), 12, ink: ink) {
                if added {
                    line(x - 4.2, y, x - 1.2, y + 3.2, ink, 1.7)
                    line(x - 1.2, y + 3.2, x + 4.2, y - 3.6, ink, 1.7)
                } else {
                    fill(R(x - 4.25, y - 0.75, 8.5, 1.5), ink)
                    fill(R(x - 0.75, y - 4.25, 1.5, 8.5), ink)
                }
            }
            var end = row.maxX - 8
            if let time = track.duration.map(trackTime) {
                let width = ceil((time as NSString).size(withAttributes: [.font: font]).width)
                label(time, R(end - width, row.minY, width + 1, row.height), 13, ink, menuFont: font)
                end -= width + 8
            }
            if track.video == true {
                icon("clip", P(x: end - 5.5, y: y), 12, ink: ink) {
                    rounded(R(end - 11, y - 4, 11, 8), 1).edge(ink, 1)
                    triangle(P(x: end - 5.3, y: y), width: 3.4, height: 4.2, direction: P(x: 1, y: 0), ink: ink)
                }
                end -= 18
            }
            label(track.title, R(row.minX + 26, row.minY, end - row.minX - 26, row.height), 13, ink, menuFont: font)
        }
    }
}
