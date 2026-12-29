import AVFoundation
import AppKit

final class SongDialog: DialogSurface {
    private let tracks: [Track]
    private let fields: [(tag: TagField, input: PlayerField)]
    private var original: [TagField: String] = [:]
    private var status = ""
    private var search: Task<Void, Never>?
    private let summary: String
    override var initialFocus: NSView { fields[0].input }

    init(_ tracks: [Track]) {
        self.tracks = tracks
        let sets = tracks.map(app.catalog.tags)
        var rows: [(TagField, PlayerField)] = []
        func add(_ tag: TagField, _ x: CGFloat, _ row: Int, _ right: CGFloat) {
            let field = PlayerField(frame: R(x, 37 + CGFloat(row) * 30, right - x, 15.5))
            let values = Set(sets.map { $0[tag] })
            field.stringValue = values.count == 1 ? values.first! : ""
            if values.count > 1 {
                field.placeholderAttributedString = NSAttributedString(
                    string: "Different values", attributes: [.foregroundColor: NSColor.lcdInk.withAlphaComponent(0.6)])
            }
            field.setAccessibilityLabel(tag.name)
            rows.append((tag, field))
        }
        add(.title, 222, 0, 487)
        add(.artist, 222, 1, 487)
        add(.album, 222, 2, 487)
        add(.albumArtist, 222, 3, 487)
        add(.year, 222, 4, 262)
        add(.track, 322, 4, 366)
        add(.disc, 428, 4, 487)
        add(.genre, 222, 5, 487)
        add(.comment, 222, 6, 487)
        fields = rows
        for (tag, field) in rows { original[tag] = field.stringValue }
        summary = tracks.count == 1 ? Self.describe(tracks[0]) : "\(tracks.count) songs selected"
        super.init(
            tracks.count == 1 ? "Song Details" : "Edit \(tracks.count) Songs", size: NSSize(width: 504, height: 316),
            primary: "Save", secondary: "Cancel")
        for (_, field) in fields {
            field.target = self
            field.action = #selector(accept)
            addSubview(field)
        }
        linkTabs(fields.map(\.input))
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func describe(_ track: Track) -> String {
        var parts = [String]()
        if let file = app.offline.file(for: track), let audio = try? AVAudioFile(forReading: file) {
            let seconds = Double(audio.length) / audio.processingFormat.sampleRate
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            parts = [
                file.pathExtension.uppercased(), trackTime(seconds),
                seconds > 0 ? "\(Int(Double(size) * 0.008 / seconds)) kbps" : "",
                "\(Int(audio.processingFormat.sampleRate)) Hz",
                audio.processingFormat.channelCount == 1 ? "mono" : "stereo",
                ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file),
            ]
        } else if let duration = app.catalog.duration(track) {
            parts = [trackTime(duration)]
        }
        if let plays = app.prefs.counts[track.location] { parts.append("played \(plays)×") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    override func accept() {
        window?.makeFirstResponder(nil)
        var changes: [TagField: String] = [:]
        for (tag, field) in fields where field.stringValue != original[tag] { changes[tag] = field.stringValue }
        guard !changes.isEmpty else {
            super.accept()
            return
        }
        let problems = app.catalog.edit(tracks, changes)
        if problems.isEmpty {
            super.accept()
        } else {
            for (tag, _) in changes where tracks.count > 1 { original[tag] = changes[tag] }
            PlayerDialog("Song Details", text: problems.joined(separator: "\n\n")).run()
        }
    }
    private func find() {
        guard let track = tracks.first, search == nil else { return }
        status = "Searching…"
        needsDisplay = true
        search = Task { @MainActor [weak self] in
            defer {
                self?.search = nil
                self?.needsDisplay = true
            }
            do {
                let found = try await app.catalog.findDetails(track)
                guard let self else { return }
                for (tag, field) in self.fields where field.stringValue.isEmpty {
                    if let value = found.values[tag] { field.stringValue = value }
                }
                if let art = found.art, NSImage(data: art) != nil {
                    let file = app.catalog.artFile(track)
                    try FileManager.default.createDirectory(
                        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try art.write(to: file)
                    app.catalog.forgetArt(track)
                }
                self.status = "Found. Check it, then save."
            } catch { self?.status = error.localizedDescription }
        }
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if id == "find" {
            find()
        } else if id.hasPrefix("rate:"), let stars = Int(id.dropFirst(5)) {
            app.catalog.rate(tracks, app.catalog.rating(tracks[0]) == stars ? 0 : stars)
        } else {
            super.clicked(id, event)
        }
    }
    override func paintContent() {
        paintArt(tracks[0], R(11, 31, 118, 118))
        let rating = app.catalog.rating(tracks[0])
        for n in 1...5 {
            let center = P(x: 30 + CGFloat(n - 1) * 20, y: 166)
            star(center, 8, on: n <= rating, .caseInk, dim: 0.22)
            hit("rate:\(n)", R(center.x - 10, 155, 20, 22))
        }
        for (tag, field) in fields {
            let small = tag == .track || tag == .disc
            let width: CGFloat = small ? 44 : 80
            label(
                small ? (tag == .track ? "Track" : "Disc") : tag.name,
                R(field.frame.minX - width - 5 + (small ? 4 : 0), field.frame.midY - 8.5, width, 17), 12.5, .caseInk, bold: true,
                as: "field")
            LibrarySearch.drawGlass(field.frame.insetBy(dx: -7, dy: -5.5))
        }
        label(summary, R(13, 246, w - 26, 14), 11.5, .caseInk, as: "details")
        let place = tracks.count == 1 ? tracks[0].location : ""
        label(status.isEmpty ? place : status, R(13, 259, w - 26, 14), 11.5, NSColor.caseInk.withAlphaComponent(0.8),
            as: "status")
    }
    override func paintFooterSpace(_ space: R) {
        guard tracks.count == 1 else {
            super.paintFooterSpace(space)
            return
        }
        footerSocket("find", "Find Art and Details", in: R(space.minX, space.minY, 150, space.height))
        footerTrim(from: space.minX + 150, to: space.maxX, midY: space.midY)
    }
}

final class JumpDialog: DialogSurface, NSTextFieldDelegate {
    let field: PlayerField
    private var matches: [Int] = []
    private var cursor = 0
    private var offset = 0
    private let page = 12
    private let viewport = R(9.5, 62, 468, 12 * 19)
    private let words: [String]
    override var initialFocus: NSView { field }
    var chosen: Int? { matches.indices.contains(cursor) ? matches[cursor] : nil }

    init() {
        field = PlayerField(frame: R(17, 35, 470, 15.5))
        words = app.prefs.queue.tracks.enumerated().map { i, track in
            Self.plain("\(i + 1) " + track.title + " " + app.catalog.tags(track)[.album])
        }
        super.init("Jump to File", size: NSSize(width: 504, height: 332), primary: "Play", secondary: "Cancel")
        field.delegate = self
        field.setAccessibilityLabel("Find a song in the playlist")
        field.target = self
        field.action = #selector(accept)
        addSubview(field)
        search()
        cursor = matches.firstIndex(of: app.prefs.queue.index) ?? 0
        offset = max(0, min(cursor - page / 2, matches.count - page))
    }
    required init?(coder: NSCoder) { fatalError() }
    private static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
    private func search() {
        let wanted = Self.plain(field.stringValue).split(separator: " ")
        matches = words.indices.filter { i in wanted.allSatisfy { words[i].contains($0) } }
        // A number on its own goes straight to that place in the playlist.
        if let number = Int(field.stringValue), let i = matches.firstIndex(of: number - 1) {
            matches.insert(matches.remove(at: i), at: 0)
        }
        cursor = 0
        offset = 0
        needsDisplay = true
    }
    func controlTextDidChange(_ notification: Notification) { search() }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): move(1)
        case #selector(NSResponder.moveUp(_:)): move(-1)
        case #selector(NSResponder.scrollPageDown(_:)), #selector(NSResponder.pageDown(_:)): move(page)
        case #selector(NSResponder.scrollPageUp(_:)), #selector(NSResponder.pageUp(_:)): move(-page)
        case #selector(NSResponder.cancelOperation(_:)): cancelOperation(nil)
        default: return false
        }
        return true
    }
    private func move(_ delta: Int) {
        cursor = max(0, min(matches.count - 1, cursor + delta))
        offset = min(cursor, max(offset, cursor - page + 1))
        needsDisplay = true
    }
    override var scrollBar: LibraryScrollBar? {
        LibraryScrollBar(
            viewport: viewport, page: CGFloat(page), maximum: CGFloat(max(0, matches.count - page)),
            position: CGFloat(offset))
    }
    override func scroll(to position: CGFloat) {
        offset = max(0, min(matches.count - page, Int(position.rounded())))
        needsDisplay = true
    }
    override func rowName(_ i: Int) -> String? {
        matches.indices.contains(i) ? app.prefs.queue.tracks[matches[i]].title : nil
    }
    override func started(_ p: P, _ event: NSEvent) {
        if pressed.hasPrefix("entry:"), let i = Int(pressed.dropFirst(6)) { cursor = i }
        super.started(p, event)
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if id.hasPrefix("entry:") {
            if event.clickCount == 2 { accept() }
        } else {
            super.clicked(id, event)
        }
    }
    override func accept() { if chosen != nil { super.accept() } }
    override func paintContent() {
        LibrarySearch.drawGlass(field.frame.insetBy(dx: -7, dy: -5.5))
        if field.stringValue.isEmpty {
            label("Type part of a title, artist or album", field.frame.insetBy(dx: 3, dy: -1), 13, NSColor.lcdInk.withAlphaComponent(0.7),
                as: "search")
        }
        paintList(viewport, "dialog")
        paintFrame(viewport)
        if matches.isEmpty {
            label("No matching songs", viewport, 13, .rowInk(selected: false), center: true, as: "empty")
        }
        for i in offset..<max(offset, min(matches.count, offset + page)) {
            let row = R(viewport.minX, viewport.minY + CGFloat(i - offset) * 19, viewport.width, 19)
            let index = matches[i]
            let track = app.prefs.queue.tracks[index]
            hit("entry:\(i)", row)
            let done = paintLine(
                .dialog, row, track.title, on: i == cursor, hot: hover == "entry:\(i)",
                playing: index == app.prefs.queue.index, index: index,
                more: ["detail": app.catalog.duration(track).map(trackTime) ?? "", "kind": "song"]
            ) { if i == cursor { fill(row, .selectedFace) } }
            if done { continue }
            let ink = NSColor.rowInk(selected: i == cursor, playing: index == app.prefs.queue.index)
            label("\(index + 1).  " + track.title, R(row.minX + 7, row.minY, row.width - 66, 19), 13, ink, role: .list)
            label(app.catalog.duration(track).map(trackTime) ?? "", R(row.maxX - 52, row.minY, 48, 19), 13, ink, role: .list)
        }
    }
    override func paintFooterSpace(_ space: R) {
        let lcd = R(space.minX, space.minY, 116.5, space.height)
        footerDisplay(lcd, text: "\(matches.count)" + (matches.count == 1 ? " SONG" : " SONGS"))
        footerTrim(from: lcd.maxX, to: space.maxX, midY: space.midY)
    }
}

final class SmartListDialog: DialogSurface {
    private(set) var list: SmartList
    private let name: PlayerField
    private let values: [PlayerField]
    override var initialFocus: NSView { name }
    private static let count = 4

    init(_ list: SmartList?) {
        var list = list ?? SmartList(name: "", rules: [])
        while list.rules.count < Self.count { list.rules.append(SmartList.Rule()) }
        self.list = list
        name = PlayerField(frame: R(72, 37, 415, 15.5))
        name.stringValue = list.name
        name.setAccessibilityLabel("Name")
        values = list.rules.enumerated().map { i, rule in
            let field = PlayerField(frame: R(306, 102 + CGFloat(i) * 31, 181, 15.5))
            field.stringValue = rule.value
            field.setAccessibilityLabel("Value \(i + 1)")
            return field
        }
        super.init(
            list.name.isEmpty ? "New Smart List" : "Edit Smart List", size: NSSize(width: 504, height: 276),
            primary: "Save", secondary: "Cancel")
        for field in [name] + values {
            field.target = self
            field.action = #selector(accept)
            addSubview(field)
        }
        linkTabs([name] + values)
    }
    required init?(coder: NSCoder) { fatalError() }

    func options(_ menu: String) -> [(title: String, id: String, on: Bool)] {
        let parts = menu.split(separator: ":").map(String.init)
        guard parts.count == 3, let i = Int(parts[1]), list.rules.indices.contains(i) else { return [] }
        if parts[2] == "field" {
            return SmartList.Field.allCases.map { ($0.name, "\(menu):\($0.rawValue)", list.rules[i].field == $0) }
        }
        let tests: [SmartList.Test] =
            list.rules[i].field.isText ? [.contains, .lacks, .equals] : [.atLeast, .atMost, .equals]
        return tests.map { ($0.name, "\(menu):\($0.rawValue)", list.rules[i].test == $0) }
    }
    func pick(_ id: String) {
        let parts = id.split(separator: ":").map(String.init)
        guard parts.count == 4, let i = Int(parts[1]) else { return }
        if let field = SmartList.Field(rawValue: parts[3]), parts[2] == "field" {
            if field.isText != list.rules[i].field.isText { list.rules[i].test = field.isText ? .contains : .atLeast }
            list.rules[i].field = field
        } else if let test = SmartList.Test(rawValue: parts[3]) {
            list.rules[i].test = test
        }
        needsDisplay = true
    }
    override func accept() {
        window?.makeFirstResponder(nil)
        list.name = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        for i in values.indices { list.rules[i].value = values[i].stringValue.trimmingCharacters(in: .whitespaces) }
        guard !list.name.isEmpty else {
            window?.makeFirstResponder(name)
            return
        }
        guard list.rules.contains(where: { !$0.value.isEmpty }) else {
            window?.makeFirstResponder(values[0])
            return
        }
        super.accept()
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if id == "any" {
            list.any.toggle()
        } else if id.hasPrefix("Smart:"), let r = hits.first(where: { $0.0 == id })?.1 {
            app.popup.open(id, in: self, at: P(x: r.minX, y: r.maxY))
        } else {
            super.clicked(id, event)
        }
    }
    override func paintContent() {
        label("Name", R(14.5, name.frame.midY - 8.5, 50, 17), 12.5, .caseInk, bold: true, as: "field")
        LibrarySearch.drawGlass(name.frame.insetBy(dx: -7, dy: -5.5))
        label("Show songs that match", R(14.5, 66, 146, 20.5), 12.5, .caseInk, bold: true, as: "field")
        footerSocket("any", list.any ? "Any rule" : "Every rule", in: R(162, 66, 92, 20.5))
        for (i, rule) in list.rules.enumerated() {
            let y = values[i].frame.midY - 10.25
            footerSocket("Smart:\(i):field", rule.field.name, in: R(12, y, 146, 20.5))
            footerSocket("Smart:\(i):test", rule.test.name, in: R(162, y, 128, 20.5))
            LibrarySearch.drawGlass(values[i].frame.insetBy(dx: -7, dy: -5.5))
        }
    }
    override func paintFooterSpace(_ space: R) {
        label("Rules without a value are ignored.", space.insetBy(dx: 5, dy: 0), 12, .caseInk, as: "status")
    }
}
