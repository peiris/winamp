import AppKit

final class LibraryView: Surface, NSTextFieldDelegate {
    let isQueue: Bool
    var expandedHeight: CGFloat?
    var section = "YouTube"
    private var wantedSidebar: CGFloat = 163 {
        didSet { if wantedSidebar != oldValue { needsLayout = true } }
    }
    var sidebar: CGFloat { min(wantedSidebar, max(139, w - 456)) }
    var split: CGFloat = 0.48
    var offset = 0
    var horizontal: CGFloat = 0
    private var queueWidth: CGFloat = 0
    private var grab: CGFloat = 0
    private var horizontalThumb = R.zero
    private var queueIndexes = [Int]()
    var selected = IndexSet() {
        didSet {
            if showingResults && selected != oldValue {
                pendingResult = !enqueueResults && !selected.isEmpty
            }
        }
    }
    var anchor = 0
    var sortColumn = ""
    var ascending = true
    var stations: [Track] = []
    var loading = ""
    private var lookup: Task<Void, Never>?
    private var musicFilter: YouTubeMusic.Filter = .songs
    private var results: [Track]?
    private var resultMessage = ""
    private var enqueueResults = false
    private var pendingResult = false
    var showingResults: Bool { section == "YouTube" && results != nil }
    var filter = ""
    var dragIndex: Int?
    var collapsed = Set<String>()
    let search = PlayerField(frame: .zero)
    let suggestions = SearchSuggestions()
    var searchBar: LibrarySearch {
        if let part = skinLayout?.part("search") {
            return LibrarySearch(part.frame, showsModes: section == "YouTube")
        }
        return LibrarySearch(left: left, width: w, showsModes: section == "YouTube")
    }
    var rows: [Track] = []
    override var skinWindow: SkinWindow? {
        isQueue ? (expandedHeight == nil ? .playlist : nil) : .library
    }
    private var part: SkinLayout.Part? { skinLayout?.part("list") }
    private var barWidth: CGFloat { part?.bar ?? LibraryScrollBar.width }
    var left: CGFloat { part?.frame.minX ?? (isQueue ? 9.5 : sidebar + 13) }
    var top: CGFloat { part.map { $0.frame.minY + (isQueue ? 0 : 26.5) } ?? (isQueue ? 48 : 73) }
    var rowHeight: CGFloat { (isQueue ? part?.row : nil) ?? (isQueue ? 16.0 : 19) }
    private var tableRect: R {
        R(left, top, tableWidth, (part?.frame.maxY ?? h - Footer.height) - top - (isQueue ? 0 : 15.5))
    }
    var visibleCount: Int { max(1, Int((tableRect.height - 1) / rowHeight)) }
    var maxOffset: Int { max(0, rows.count - visibleCount) }
    var tableWidth: CGFloat { max(1, (part?.frame.maxX ?? w - 9.5) - barWidth - left) }
    private var resultsWidth: CGFloat { tableWidth + barWidth }
    private var verticalBar: LibraryScrollBar {
        LibraryScrollBar(
            viewport: tableRect, page: CGFloat(visibleCount), maximum: CGFloat(maxOffset),
            position: CGFloat(offset), width: barWidth, arrows: part?.arrows ?? true)
    }
    var columns: CGFloat { showingResults ? tableWidth : max(tableWidth, isQueue ? queueWidth : 1002) }
    var titleWidth: CGFloat {
        showingResults ? tableWidth - 84 : min(floor(columns * split), max(min(252, tableWidth), tableWidth - 144))
    }
    var divider: CGFloat { left + titleWidth - horizontal }
    var selectedTracks: [Track] { selected.compactMap { rows.indices.contains($0) ? rows[$0] : nil } }
    init(queue: Bool) {
        isQueue = queue
        super.init(frame: .zero)
        if !queue {
            search.delegate = self
            search.target = self
            search.action = #selector(submit)
            search.setAccessibilityLabel(LibrarySearch.prompt)
            search.setAccessibilityPlaceholderValue(LibrarySearch.prompt)
            addSubview(search)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        guard !isQueue else { return }
        search.isHidden = skinLayout != nil && skinLayout?.part("search") == nil
        search.frame = searchBar.editor
    }
    func controlTextDidChange(_ notification: Notification) {
        setNeedsDisplay(searchBar.bounds)
        suggestions.update(in: self)
    }
    func controlTextDidEndEditing(_ notification: Notification) {
        setNeedsDisplay(searchBar.bounds)
        guard !suggestions.items.isEmpty else {
            suggestions.dismiss(in: self)
            return
        }
        // NSWindow ends editing before sending mouseDown. Let that event
        // identify a pressed suggestion before deciding whether to dismiss.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.search.currentEditor() == nil,
                self.suggestions.index(for: self.pressed) == nil
            else { return }
            self.suggestions.dismiss(in: self)
        }
    }
    func controlTextDidBeginEditing(_ notification: Notification) {
        styleSearchEditor()
    }
    func styleSearchEditor() {
        search.textColor = .lcdInk
        search.styleEditor()
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        if suggestions.handle(selector, in: self) { return true }
        // Return moves keyboard navigation to the results. AppKit's normal
        // single-line field action would select the query again after submission.
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        submit()
        return true
    }
    private func clearSearch() {
        suggestions.dismiss(in: self)
        search.stringValue = ""
        if showingResults {
            resetMusic()
            offset = 0
            filter = ""
            rebuild()
        }
        needsDisplay = true
        window?.makeFirstResponder(search)
    }
    @objc func submit() {
        suggestions.dismiss(in: self)
        let text = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            if showingResults { clearSearch() } else { window?.makeFirstResponder(search) }
            return
        }
        window?.makeFirstResponder(self)
        app.enter(text, enqueue: NSEvent.modifierFlags.contains(.shift))
    }
    private func resetMusic() {
        lookup?.cancel()
        lookup = nil
        results = nil
        pendingResult = false
        enqueueResults = false
        selected = []
    }
    func findMusic(_ text: String, enqueue: Bool) {
        lookup?.cancel()
        results = []
        enqueueResults = enqueue
        resultMessage = "Searching YouTube…"
        search.stringValue = text
        choose("YouTube", focusSearch: false)
        window?.makeFirstResponder(self)
        let filter = musicFilter
        lookup = Task { @MainActor [weak self] in
            do {
                try Task.checkCancellation()
                let items = try await app.music.search(text, filter: filter)
                guard let self, !Task.isCancelled else { return }
                self.showResults(items)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.resultMessage = error.localizedDescription
                self.rebuild()
            }
        }
    }
    func showResults(_ items: [Track]) {
        results = items
        resultMessage = "No playable results. Try a different search."
        rebuild()
        if !rows.isEmpty { reveal(0) }
    }
    func activateMusic(enqueue: Bool) {
        perform(enqueue || enqueueResults ? "enqueue" : "playSelection")
    }
    // Capture the visible sort/filter order only when playback is requested.
    // Browsing a second search must never replace an active queue.
    @discardableResult
    func cueResults(explicit: Bool = false) -> Bool {
        guard showingResults, explicit || pendingResult,
            let index = selected.first, rows.indices.contains(index)
        else { return false }
        let single = selected.count == 1
        app.prefs.queue.tracks = single ? rows : selectedTracks
        app.prefs.queue.select(single ? index : 0)
        pendingResult = false
        return true
    }
    func followPlayback(_ track: Track) {
        if showingResults, let i = rows.firstIndex(where: { $0.url == track.url }) { reveal(i) }
        pendingResult = false
    }
    func rebuild() {
        if isQueue {
            let tracks = app.prefs.queue.tracks
            if tracks != rows {
                let font = NSFont(name: "Arial-BoldMT", size: 11) ?? NSFont.boldSystemFont(ofSize: 11)
                queueWidth =
                    tracks.enumerated().map { i, t in
                        ceil(("\(i+1).  " + t.title as NSString).size(withAttributes: [.font: font]).width)
                            + 76
                    }.max() ?? 0
            }
            rows = tracks
        } else {
            let p = app.prefs
            let chosen = selectedTracks.map(\.url)
            switch section {
            case "Bookmarks": rows = p.bookmarks
            case "Playlists": rows = p.queue.tracks
            case "Radio Browser": rows = stations
            case "Recently Played": rows = p.recent
            case "Recently Added": rows = p.library.reversed()
            case "Never Played": rows = p.library.filter { p.counts[$0.location] == nil }
            case "Most Played":
                rows = p.recent.sorted {
                    p.counts[$0.location, default: 0] > p.counts[$1.location, default: 0]
                }
            case "YouTube": rows = results ?? p.recent.filter { $0.youtube != nil }
            default: rows = p.library
            }
            // Sorting or filtering must preserve the identity of duplicate queue entries.
            var indexes = Array(rows.indices)
            if !filter.isEmpty {
                indexes.removeAll {
                    !rows[$0].title.localizedCaseInsensitiveContains(filter)
                        && !rows[$0].location.localizedCaseInsensitiveContains(filter)
                }
            }
            if !sortColumn.isEmpty {
                indexes.sort { a, b in
                    if showingResults && sortColumn == "location" {
                        let first = rows[a].duration ?? 0
                        let second = rows[b].duration ?? 0
                        return ascending ? first < second : first > second
                    }
                    let first = sortColumn == "title" ? rows[a].title : rows[a].location
                    let second = sortColumn == "title" ? rows[b].title : rows[b].location
                    return first.localizedStandardCompare(second)
                        == (ascending ? .orderedAscending : .orderedDescending)
                }
            }
            queueIndexes = section == "Playlists" ? indexes : []
            rows = indexes.map { rows[$0] }
            if selectedTracks.map(\.url) != chosen {
                var remaining = chosen.reduce(into: [URL: Int]()) { $0[$1, default: 0] += 1 }
                selected = IndexSet(
                    rows.indices.filter {
                        guard let count = remaining[rows[$0].url], count > 0 else { return false }
                        remaining[rows[$0].url] = count - 1
                        return true
                    })
                anchor = selected.first ?? 0
            }
        }
        offset = min(maxOffset, offset)
        selected = selected.intersection(IndexSet(integersIn: rows.indices))
        horizontal = min(max(0, columns - tableWidth), horizontal)
        needsDisplay = true
    }
    func reveal(_ i: Int) {
        if i < offset { offset = i }
        if i >= offset + visibleCount { offset = max(0, i - visibleCount + 1) }
        selected = IndexSet(integer: i)
        anchor = i
        needsDisplay = true
    }
    func choose(_ name: String, focusSearch: Bool = true) {
        suggestions.dismiss(in: self)
        if name == "Online Media" {
            choose("YouTube")
            return
        }
        selected = []
        offset = 0
        horizontal = 0
        anchor = 0
        filter = ""
        sortColumn = ""
        section = name
        if name != "YouTube" {
            resetMusic()
            musicFilter = .songs
        }
        needsLayout = true
        layoutSubtreeIfNeeded()
        if name == "Radio Browser" && stations.isEmpty { loadRadio() }
        if name == "YouTube" && focusSearch { window?.makeFirstResponder(search) }
        rebuild()
    }
    func loadRadio() {
        loading = "Loading the station directory…"
        needsDisplay = true
        Task { @MainActor in
            struct Station: Decodable {
                let name: String
                let resolvedURL: String
                enum CodingKeys: String, CodingKey {
                    case name
                    case resolvedURL = "url_resolved"
                }
            }
            for server in ["de1", "de2", "at1"] {
                var request = URLRequest(
                    url: URL(
                        string:
                            "https://\(server).api.radio-browser.info/json/stations/topclick/500?hidebroken=true"
                    )!)
                request.setValue("winamp-mac/1.0", forHTTPHeaderField: "User-Agent")
                request.timeoutInterval = 8
                guard let (data, _) = try? await URLSession.shared.data(for: request),
                    let decoded = try? JSONDecoder().decode([Station].self, from: data)
                else { continue }
                stations = decoded.compactMap { station in
                    guard let t = Track.link(station.resolvedURL), t.url.scheme == "https" else {
                        return nil
                    }
                    return Track(t.url, title: station.name.trimmingCharacters(in: .whitespaces))
                }
                if !stations.isEmpty { break }
            }
            loading = stations.isEmpty ? "Couldn’t load stations. Click Reload to try again." : ""
            rebuild()
        }
    }
    override func doubleTitle() { toggleShade() }
    override func paint() {
        if expandedHeight != nil {
            paintPlaylistShade()
            return
        }
        paintCase(isQueue ? "playlist" : "library", below: 41, controls: 57.5)
        titlebar(isQueue ? "PLAYLIST EDITOR" : "MEDIA LIBRARY", isQueue ? "pl" : "ml")
        menubar(isQueue ? ["File", "Playlist", "Sort", "Help"] : ["Library.File", "Library.View", "Help"])
        if !isQueue {
            paintSidebar()
            paintSearch()
        }
        let table = tableRect
        paintTable()
        if isQueue {
            paintPlaylistButtons()
        } else {
            paintHorizontalScrollBar(table)
            paintLibraryControls()
        }
        let window = isQueue ? "window.playlist" : "window.library"
        if !SkinTheme.current.hasArt(for: window) { grip(R(w - 21.5, h - 21.5, 20.5, 20.5)) }
        hit("resize", R(w - 20.5, h - 20.5, 20.5, 20.5))
        paintOver()
    }
    override func paintOver() { if !isQueue { suggestions.draw(in: self) } }
    func paintSearch() { searchBar.draw(in: self, filter: musicFilter) }
    func paintTable() {
        let table = tableRect
        paintLayoutList(R(table.minX, table.minY, table.width, table.height))
        outline(table.insetBy(dx: -1, dy: -1), NSColor(0x191b20))
        if !isQueue {
            NSGraphicsContext.saveGraphicsState()
            let header = R(left - 1, top - 26.5, resultsWidth + 1, 26.5)
            header.clip()
            gradient(header, 0xdce0e8, 0xbac0cc)
            outline(header, NSColor(0x292938))
            if divider > header.minX && divider < left + tableWidth {
                line(divider, header.minY, divider, header.maxY, NSColor(0x292938))
                line(divider + 1, header.minY + 1, divider + 1, header.maxY - 1, NSColor(0xf2f5fb))
            }
            let names =
                showingResults
                ? [enqueueResults ? "Artist - Title (Enter to enqueue)" : "Artist - Title", "Length"]
                : section == "Bookmarks"
                    ? ["Bookmark Title", "Bookmark Filename/URL"] : ["Title", "Filename/URL"]
            let columnsShown = divider < left + tableWidth ? 0...1 : 0...0
            for i in columnsShown {
                let r =
                    i == 0
                    ? R(left - horizontal, header.minY, titleWidth, header.height)
                    : R(divider, header.minY, columns - titleWidth + 17, header.height)
                let id = i == 0 ? "title" : "location"
                label(
                    names[i] + (sortColumn == id ? (ascending ? "  ▲" : "  ▼") : ""), r.insetBy(dx: 6, dy: 0),
                    13, .caseInk)
                hit(id, r.intersection(header))
            }
            if !showingResults && divider > left && divider < left + tableWidth {
                hit("divider", R(divider - 3.5, top - 25, 7, 25))
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.saveGraphicsState()
        table.clip()
        if rows.isEmpty {
            let prompt =
                isQueue
                ? "Drop files or a YouTube link here"
                : (!filter.isEmpty
                    ? "No matches for “\(filter)”"
                    : section == "Radio Browser"
                        ? loading
                        : section == "YouTube"
                            ? (showingResults
                                ? resultMessage : "Search YouTube")
                            : "No items in \(section)")
            label(prompt, table.insetBy(dx: 9.5, dy: 0), 14.5, .rowInk(selected: false), center: true)
        }
        if isQueue {
            paintQueueRows(table)
        } else if offset < rows.count {
            for i in offset..<min(rows.count, offset + visibleCount) {
                let row = rows[i]
                let y = top + CGFloat(i - offset) * 19
                let r = R(left, y, tableWidth, 19)
                if selected.contains(i) { fill(r, .selectedFace) }
                let ink = NSColor.rowInk(selected: selected.contains(i))
                label(row.title, R(left + 6 - horizontal, y, titleWidth - 11, 19), 13, ink, role: .list)
                let detail = showingResults ? row.duration.map(trackTime) ?? "—" : row.location
                label(detail, R(divider + 6, y, columns - titleWidth - 9.5, 19), 13, ink, role: .list)
                hit("row\(i)", r)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        verticalBar.draw(in: self)
        if skinLayout != nil && !isQueue { paintHorizontalScrollBar(table) }
    }
    func paintSidebar() {
        // Follow the lower edge of the results horizontal scrollbar.
        let own = skinLayout?.part("sidebar")?.frame
        let r = own ?? R(7, 48, sidebar - 7, h - 90)
        paintLayoutList(r)
        outline(r.insetBy(dx: -1, dy: -1), NSColor(0x151925))
        if own == nil { hit("sidebar", R(sidebar, r.minY, 12, r.height)) }
        let sidebar = r.maxX
        let x0 = r.minX - 7
        var y = r.minY + 3.5
        for (group, items) in [
            ("Online Media", ["YouTube", "Radio Browser"]),
            ("Local Library", ["Audio", "Most Played", "Recently Added", "Recently Played", "Never Played"]),
            ("Playlists", []), ("Bookmarks", []),
        ] {
            let visible = collapsed.contains(group) ? [] : items
            for name in [group] + visible where y + 19 < r.maxY {
                let row = R(x0 + 8.5, y, r.width - 2.5, 19)
                if section == name { fill(row, NSColor(0x577ab4, .selection)) }
                let child = name != group
                if child {
                    for k in stride(from: 0, to: name == items.last ? 9.5 : 19, by: 2.5) {
                        fill(R(x0 + 19, y + CGFloat(k), 1, 1), NSColor(0xbbcbea))
                    }
                    fill(R(x0 + 19, y + 9.5, 9.5, 1), NSColor(0x9baecb))
                }
                let x: CGFloat = x0 + (child ? 32.5 : items.isEmpty ? 12 : 29)
                let ink = NSColor.rowInk(selected: section == name)
                label(name, R(x, y, sidebar - x, 19), 13, ink, role: .list)
                hit("nav:" + name, row)
                if !child && !items.isEmpty {
                    outline(R(x0 + 14.5, y + 5, 9.0, 9.0), NSColor(0xdce7fc))
                    line(x0 + 16.3, y + 9.5, x0 + 21.5, y + 9.5, ink, 0.9)
                    if collapsed.contains(group) { line(x0 + 19, y + 7, x0 + 19, y + 12, ink, 0.9) }
                    hit("fold:" + group, R(x0 + 8.5, y, 19, 19))
                }
                y += 20
            }
        }
    }
    private func paintHorizontalScrollBar(_ r: R) {
        let x = r.maxX
        fill(R(left, r.maxY, resultsWidth, 15.5), NSColor(0x152b59, .list))
        button("left", "", R(left, r.maxY, 17, 15.5), enabled: horizontal > 0)
        button(
            "right", "", R(x, r.maxY, 17, 15.5), enabled: horizontal < columns - tableWidth
        )
        let rail = resultsWidth - 33.5
        let span =
            SkinTheme.current.art["scrollKey.thumbAcross"]?.handleLength(width: 15.5)
            ?? max(17, rail * tableWidth / columns)
        horizontalThumb = R(
            left + 17 + (rail - span) * horizontal / max(1, columns - tableWidth), r.maxY, span, 15.5)
        if columns > tableWidth { hit("hscroll", R(left + 17, r.maxY, rail, 15.5)) }
        button("hthumb", "", horizontalThumb, enabled: columns > tableWidth)
    }
    override func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        (window as? AmpWindow)?.resize(
            NSSize(width: max(App.startWidth, width), height: max(isQueue ? 197 : 342, height)))
        rebuild()
    }
    func scrollColumns(_ delta: CGFloat) {
        horizontal = min(columns - tableWidth, max(0, horizontal + delta))
        needsDisplay = true
    }
    override func scrollWheel(with event: NSEvent) {
        suggestions.dismiss(in: self)
        let steps = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 8 : event.scrollingDeltaY
        if steps != 0 { offset = min(maxOffset, max(0, offset - Int(steps.rounded(.awayFromZero)))) }
        scrollColumns(-event.scrollingDeltaX)
        needsDisplay = true
    }
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if !suggestions.items.isEmpty { suggestions.highlight(hover) }
    }
    override func mouseDown(with event: NSEvent) {
        // The field's small inset leaves space for the top and bottom glass bevels.
        if !isQueue {
            let p = point(event)
            let bar = searchBar
            let id = target(p)
            if suggestions.index(for: id) != nil {
                pressed = id
                needsDisplay = true
                return
            }
            if (id.isEmpty && bar.field.contains(p)) || (bar.clear.contains(p) && search.stringValue.isEmpty)
            {
                pressed = "inactive"
                window?.makeFirstResponder(search)
                return
            }
            suggestions.dismiss(in: self)
        }
        super.mouseDown(with: event)
    }
    override func started(_ p: P, _ event: NSEvent) {
        if pressed.hasPrefix("row"), let i = Int(pressed.dropFirst(3)), rows.indices.contains(i) {
            if event.modifierFlags.contains(.shift) {
                anchor = min(anchor, rows.count - 1)
                selected = IndexSet(integersIn: min(anchor, i)...max(anchor, i))
            } else if event.modifierFlags.contains(.command) {
                if selected.contains(i) { selected.remove(i) } else { selected.insert(i) }
                anchor = i
            } else {
                selected = IndexSet(integer: i)
                anchor = i
            }
            return
        }
        switch pressed {
        case "thumb": grab = p.y - verticalBar.thumb.minY
        case "hthumb": grab = p.x - horizontalThumb.minX
        case "scroll":
            offset = Int(verticalBar.pageTarget(at: p.y))
        case "hscroll":
            horizontal = max(
                0,
                min(
                    columns - tableWidth, horizontal + (p.x < horizontalThumb.minX ? -tableWidth : tableWidth)
                ))
        default: dragged(p, event)
        }
    }
    override func dragged(_ p: P, _ event: NSEvent) {
        switch pressed {
        case "thumb":
            offset = Int(verticalBar.dragTarget(at: p.y, grab: grab).rounded())
        case "hthumb":
            let travel = max(1, resultsWidth - 33.5 - horizontalThumb.width)
            horizontal = max(
                0, min(columns - tableWidth, (p.x - left - 17 - grab) * (columns - tableWidth) / travel))
        case "sidebar":
            wantedSidebar = max(139, min(w - 456, p.x))
            rebuild()
        case "divider" where !showingResults:
            split = min(0.86, max(0.18, (p.x - left + horizontal) / columns))
        default:
            if pressed.hasPrefix("row") && isQueue {
                dragIndex = min(rows.count - 1, max(0, offset + Int((p.y - top) / rowHeight)))
            }
        }
    }
    override func mouseUp(with event: NSEvent) {
        if suggestions.index(for: pressed) != nil && target(point(event)) != pressed {
            pressed = ""
            suggestions.dismiss(in: self)
            return
        }
        if !isQueue && pressed.hasPrefix("row") && app.list.isVisible
            && app.list.frame.contains(NSEvent.mouseLocation) && !bounds.contains(point(event))
        {
            app.add(selectedTracks, replace: false)
            pressed = ""
            return
        }
        if let dest = dragIndex, let source = Int(pressed.dropFirst(3)), dest != source,
            rows.indices.contains(source), rows.indices.contains(dest)
        {
            app.reorder(source, dest)
            reveal(dest)
        }
        dragIndex = nil
        super.mouseUp(with: event)
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if let i = suggestions.index(for: id) {
            suggestions.submit(i, in: self, enqueue: event.modifierFlags.contains(.shift))
            return
        }
        if id.hasPrefix("music:"), let kind = YouTubeMusic.Filter(rawValue: String(id.dropFirst(6))) {
            musicFilter = kind
            let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty || Track.link(query) != nil {
                window?.makeFirstResponder(search)
            } else {
                findMusic(query, enqueue: enqueueResults)
            }
            return
        }
        if id.hasPrefix("nav:") {
            choose(String(id.dropFirst(4)))
            return
        }
        if id.hasPrefix("fold:") {
            let group = String(id.dropFirst(5))
            if collapsed.contains(group) { collapsed.remove(group) } else { collapsed.insert(group) }
            return
        }
        if id.hasPrefix("row") {
            if event.clickCount == 2 {
                if showingResults {
                    activateMusic(enqueue: event.modifierFlags.contains(.shift))
                } else {
                    perform("playSelection")
                }
            }
            return
        }
        if skinLayout != nil && SkinLayout.controls.values.contains(id) && id != "shade"
            || ["visual", "time", "info"].contains(id)
        {
            super.clicked(id, event)
            return
        }
        switch id {
        case "searchSubmit": submit()
        case "searchClear": clearSearch()
        case "up": offset = max(0, offset - 1)
        case "down": offset = min(maxOffset, offset + 1)
        case "left": horizontal = max(0, horizontal - 35)
        case "right": horizontal = min(columns - tableWidth, horizontal + 35)
        case "title", "location":
            ascending = sortColumn == id ? !ascending : true
            sortColumn = id
            selected = []
            rebuild()
        case "Add", "Rem", "Sel", "Misc", "Manage", "libraryMenu":
            app.popup.open(id, in: self, at: point(event))
        case "shade": toggleShade()
        case "system", "pl", "ml": super.clicked(id, event)
        default: perform(id)
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        suggestions.dismiss(in: self)
        window?.makeKey()
        let id = target(point(event))
        if id.hasPrefix("row"), let i = Int(id.dropFirst(3)) {
            if !selected.contains(i) { reveal(i) }
            app.popup.open("Rows", in: self, at: point(event))
        } else {
            super.rightMouseDown(with: event)
        }
    }
    func perform(_ command: String) {
        let tracks = selectedTracks
        switch command {
        case "playSelection":
            if cueResults(explicit: true) {
                app.playAt(app.prefs.queue.index, keepOrder: true)
            } else if isQueue || section == "Playlists" {
                if let i = selected.first, rows.indices.contains(i) {
                    app.playAt(isQueue ? i : queueIndexes[i])
                }
            } else if !tracks.isEmpty {
                app.add(tracks, replace: true)
            }
        case "enqueue":
            pendingResult = false
            if !tracks.isEmpty { app.add(tracks, replace: false) }
        case "bookmark": for track in tracks { app.bookmark(track) }
        case "remove":
            if isQueue {
                app.removeQueue(selected)
            } else if showingResults {
                results?.removeAll { tracks.contains($0) }
            } else if section == "Playlists" {
                app.removeQueue(IndexSet(selected.map { queueIndexes[$0] }))
            } else if section == "Radio Browser" {
                return
            } else if section == "Bookmarks" {
                app.prefs.bookmarks.removeAll { tracks.contains($0) }
            } else if ["Most Played", "Recently Played", "YouTube"].contains(section) {
                app.prefs.recent.removeAll { tracks.contains($0) }
            } else {
                app.prefs.library.removeAll { tracks.contains($0) }
            }
            selected = []
            app.refresh()
        case "edit": if let t = tracks.first { app.edit(t) }
        case "filter":
            if filter.isEmpty {
                filter = app.prompt("Filter \(section)", placeholder: "Title or URL") ?? ""
            } else {
                filter = ""
            }
            selected = []
            offset = 0
            rebuild()
        case "reload": loadRadio()
        default: break
        }
    }
}
