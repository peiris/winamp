import AppKit

func starPath(_ center: P, _ radius: CGFloat) -> NSBezierPath {
    polygon(
        (0..<10).map { i in
            let angle = CGFloat(i) * .pi / 5 - .pi / 2
            let reach = i % 2 == 0 ? radius : radius * 0.42
            return P(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
        })
}

extension LibraryView {
    static let lists = [
        "Online Media", "YouTube", "Radio Browser", "SHOUTcast", InternetTV.section, "Bookmarks", "Playlists", "Podcasts",
    ]
    var isTV: Bool { !isQueue && section == InternetTV.section }
    var isCatalog: Bool { !isQueue && !Self.lists.contains(section) }
    var isAppleMusic: Bool { !isQueue && app.appleMusic.owns(section) }
    var isNetEase: Bool { !isQueue && app.netease.owns(section) }
    var isDirectory: Bool { isAppleMusic || isNetEase || !isQueue && ["Radio Browser", "SHOUTcast", InternetTV.section].contains(section) }
    var savedPlaylist: Int? {
        guard section.hasPrefix("playlist:") else { return nil }
        return app.catalog.store.playlists.firstIndex { "playlist:" + $0.id == section }
    }
    private var podcast: Podcast? {
        section.hasPrefix("podcast:")
            ? app.catalog.store.podcasts.first { "podcast:" + $0.feed.absoluteString == section } : nil
    }
    var sectionName: String { name(of: section) }
    func name(of id: String) -> String {
        (tree.lazy.flatMap { [(id: $0.id, name: $0.name)] + $0.items }.first { $0.id == id }
            ?? app.netease.items.first { $0.id == id })?.name ?? id
    }
    func plays(all section: String) -> Bool {
        ["playlist:", "smart:", "music:", "cd:"].contains { section.hasPrefix($0) } || showingAppleMusicResults || isNetEase
    }

    var tree: [(id: String, name: String, items: [(id: String, name: String)])] {
        let store = app.catalog.store
        let local = [
            "Audio", "Offline", "Most Played", "Recently Added", "Recently Played", "Never Played", "Top Rated",
        ].map { (id: $0, name: $0) }
        let discs = AudioCD.discs.map { (id: "cd:" + $0.path, name: $0.lastPathComponent) }
        let cd: [(id: String, name: String, items: [(id: String, name: String)])] =
            discs.isEmpty ? [] : [("Audio CD", "Audio CD", discs)]
        return cd + [
            (
                "Online Media", "Online Media",
                ["YouTube", AppleMusic.section, NetEaseMusic.section, "Radio Browser", "SHOUTcast", InternetTV.section].map {
                    (id: $0, name: $0 == NetEaseMusic.section ? "NetEase Music" : $0)
                }
            ),
            ("Local Library", "Local Library", local + store.smart.map { (id: "smart:" + $0.id, name: $0.name) }),
            (
                "Playlists", "Playlists",
                store.playlists.map { (id: "playlist:" + $0.id, name: $0.name) }
                    + app.appleMusic.lists.map { (id: $0.id, name: $0.name) }
            ),
            ("Podcasts", "Podcasts", store.podcasts.map { (id: "podcast:" + $0.feed.absoluteString, name: $0.title) }),
            ("Bookmarks", "Bookmarks", []),
        ]
    }
    struct SidebarLine {
        let id: String
        let name: String
        let level: Int
        let folds: Bool
        let last: Bool
        // The dotted line of the group above goes on beside this one.
        var passes = false
    }
    // What the folds leave open, from top to bottom.
    var sidebarLines: [SidebarLine] {
        tree.flatMap { group -> [SidebarLine] in
            let head = SidebarLine(id: group.id, name: group.name, level: 0, folds: !group.items.isEmpty, last: false)
            guard !collapsed.contains(group.id) else { return [head] }
            return [head] + group.items.enumerated().flatMap { i, item -> [SidebarLine] in
                let inner = item.id == NetEaseMusic.section ? app.netease.items : []
                let last = i == group.items.count - 1
                let line = SidebarLine(id: item.id, name: item.name, level: 1, folds: !inner.isEmpty, last: last)
                guard !collapsed.contains(item.id) else { return [line] }
                return [line] + inner.enumerated().map {
                    SidebarLine(id: $1.id, name: $1.name, level: 2, folds: false, last: $0 == inner.count - 1, passes: !last)
                }
            }
        }
    }
    var treeHeight: CGFloat { 20 * CGFloat(sidebarLines.count) }
    private var sidebarRect: R { skinLayout?.part("sidebar")?.frame ?? R(7, 48, sidebar - 7, h - 90) }
    func treeBar(_ r: R) -> LibraryScrollBar {
        LibraryScrollBar(
            viewport: R(r.minX, r.minY, r.width - 12, r.height), page: r.height,
            maximum: max(0, treeHeight + 7 - r.height), position: treeOffset, width: 12, arrows: false)
    }
    func revealSection() {
        guard !isQueue, let place = sidebarLines.firstIndex(where: { $0.id == section }) else { return }
        let y = 20 * CGFloat(place)
        if y < treeOffset { treeOffset = y }
        if y + 27 > treeOffset + sidebarRect.height { treeOffset = y + 27 - sidebarRect.height }
    }
    // Every scroll bar draws the same part names. A prefix keeps their clicks apart.
    func paintBar(_ bar: LibraryScrollBar, _ name: String) {
        let start = hits.count
        bar.draw(in: self)
        for i in start..<hits.count { hits[i].0 = name + ":" + hits[i].0 }
    }

    var paneRows: Int {
        guard !isQueue, ["Audio", "Offline", AppleMusic.section, InternetTV.section, "Radio Browser", "SHOUTcast"].contains(section),
            app.catalog.store.browsing
        else { return 0 }
        let room = listBottom - listTop
        return room > 160 ? max(3, Int((room * 0.36 - 25) / 19)) : 0
    }
    var paneHeight: CGFloat { paneRows == 0 ? 0 : 25 + CGFloat(paneRows) * 19 }
    var detailHeight: CGFloat {
        isCatalog && app.catalog.store.details && listBottom - top > 130 && detailTrack != nil ? 60 : 0
    }
    var detailTrack: Track? {
        selectedTracks.first ?? app.current.flatMap { current in rows.first { $0.url == current.url } } ?? rows.first
    }
    private var paneCount: Int { section == "Radio Browser" ? 1 : 2 }
    private func paneRect(_ i: Int) -> R {
        if paneCount == 1 { return R(left, listTop - 6.5, tableWidth, CGFloat(paneRows) * 19) }
        let half = floor((resultsWidth - 3) / 2)
        return R(left + CGFloat(i) * (half + 3), listTop - 6.5, half - barWidth, CGFloat(paneRows) * 19)
    }
    private func paneBar(_ i: Int) -> LibraryScrollBar {
        LibraryScrollBar(
            viewport: paneRect(i), page: CGFloat(paneRows), maximum: CGFloat(max(0, groups[i].count + 1 - paneRows)),
            position: CGFloat(paneOffset[i]), width: barWidth, arrows: skinLayout?.part("list")?.arrows ?? true)
    }

    func catalogRows() -> [Track] {
        let catalog = app.catalog
        if isAppleMusic { return app.appleMusic.tracks(in: section) }
        if isNetEase { return app.netease.tracks(in: section) }
        if let i = savedPlaylist { return catalog.store.playlists[i].tracks }
        if let podcast { return podcast.episodes }
        if section.hasPrefix("cd:") { return AudioCD.tracks(on: URL(fileURLWithPath: String(section.dropFirst(3)))) }
        if section == "Podcasts" {
            return podcastResults ?? catalog.store.podcasts.map { Track($0.feed, title: $0.title) }
        }
        var seen = Set<URL>()
        let all = (app.prefs.library + app.prefs.recent).filter { seen.insert($0.url).inserted }
        if section == "Top Rated" {
            return all.filter { catalog.rating($0) > 0 }.sorted { catalog.rating($0) > catalog.rating($1) }
        }
        guard let list = catalog.store.smart.first(where: { "smart:" + $0.id == section }) else { return [] }
        return all.filter { list.matches($0, in: catalog) }
    }
    func browse() {
        let catalog = app.catalog
        func names(_ tracks: [Track], _ name: (Track) -> String) -> [String] {
            Set(tracks.map(name)).sorted {
                $0.isEmpty != $1.isEmpty
                    ? $1.isEmpty : $0.localizedStandardCompare($1) == .orderedAscending
            }
        }
        if section == "Radio Browser" {
            groups = [radioCountries.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, []]
            paneOffset[0] = max(0, min(paneOffset[0], groups[0].count + 1 - paneRows))
            return
        }
        if section == "SHOUTcast" {
            func ordered(_ list: some Sequence<String>) -> [String] {
                list.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            }
            groups = [ordered(shoutcastGenres.keys), ordered(chosen[0].flatMap { shoutcastGenres[$0] } ?? [])]
            for i in 0...1 { paneOffset[i] = max(0, min(paneOffset[i], groups[i].count + 1 - paneRows)) }
            return
        }
        if isTV {
            groups[0] = names(rows) { channelInfo[$0.url]?.country ?? "" }
            if let country = chosen[0] {
                if groups[0].contains(country) {
                    rows = rows.filter { (channelInfo[$0.url]?.country ?? "") == country }
                } else {
                    chosen = [nil, nil]
                }
            }
            groups[1] = Set(rows.flatMap { channelInfo[$0.url]?.categories ?? [] }).sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
            if let category = chosen[1] {
                if groups[1].contains(category) {
                    rows = rows.filter { channelInfo[$0.url]?.categories.contains(category) == true }
                } else {
                    chosen[1] = nil
                }
            }
            for i in 0...1 { paneOffset[i] = max(0, min(paneOffset[i], groups[i].count + 1 - paneRows)) }
            return
        }
        groups[0] = names(rows, catalog.artist)
        if let artist = chosen[0] {
            if groups[0].contains(artist) {
                rows = rows.filter { catalog.artist($0) == artist }
            } else {
                chosen = [nil, nil]
            }
        }
        groups[1] = names(rows) { catalog.tags($0)[.album] }
        if let album = chosen[1] {
            if groups[1].contains(album) {
                rows = rows.filter { catalog.tags($0)[.album] == album }
            } else {
                chosen[1] = nil
            }
        }
        for i in 0...1 { paneOffset[i] = max(0, min(paneOffset[i], groups[i].count + 1 - paneRows)) }
    }
    func sorted(_ indexes: [Int], by column: Column) -> [Int] {
        let catalog = app.catalog
        let isNumber = [.length, .rating, .year, .number, .plays, .played, .added].contains(column)
        if isNumber {
            let keys = Dictionary(uniqueKeysWithValues: indexes.map { ($0, number(column, rows[$0])) })
            return indexes.sorted {
                keys[$0]! == keys[$1]! ? $0 < $1 : (keys[$0]! < keys[$1]!) == ascending
            }
        }
        let keys = Dictionary(uniqueKeysWithValues: indexes.map { i -> (Int, String) in
            let text = cell(column, rows[i])
            guard column == .artist || column == .album else { return (i, text) }
            let track = Int(catalog.tags(rows[i])[.track].prefix { $0.isNumber }) ?? 0
            let album = catalog.tags(rows[i])[.album]
            return (i, text + "\u{1}" + album + "\u{1}" + String(format: "%04d", track))
        })
        return indexes.sorted {
            keys[$0]!.localizedStandardCompare(keys[$1]!) == (ascending ? .orderedAscending : .orderedDescending)
        }
    }
    private func number(_ column: Column, _ track: Track) -> Double {
        let song = app.catalog.song(track)
        switch column {
        case .length: return app.catalog.duration(track) ?? 0
        case .rating: return Double(song.rating ?? 0)
        case .year: return Double(app.catalog.tags(track)[.year]) ?? 0
        case .number: return Double(app.catalog.tags(track)[.track].prefix { $0.isNumber }) ?? 0
        case .plays: return Double(app.prefs.counts[track.location] ?? 0)
        case .played: return song.played ?? 0
        default: return podcast?.dates[track.location] ?? song.added ?? 0
        }
    }
    private static let days: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter
    }()
    private func cell(_ column: Column, _ track: Track) -> String {
        switch column {
        case .title, .artist, .album, .genre, .year:
            return app.catalog.tags(track)[TagField(rawValue: column.rawValue)!]
        case .number: return app.catalog.tags(track)[.track]
        case .length: return app.catalog.duration(track).map(trackTime) ?? ""
        case .plays: return app.prefs.counts[track.location].map(String.init) ?? ""
        case .file: return track.location
        case .rating: return ""
        case .played, .added:
            let date = number(column, track)
            return date > 0 ? Self.days.string(from: Date(timeIntervalSince1970: date)) : ""
        }
    }

    var shownColumns: [ColumnWidth] {
        guard podcast != nil else { return app.catalog.store.columns }
        return [(Column.title, max(180, tableWidth - 146)), (.length, 60), (.added, 86)].map {
            ColumnWidth(column: $0.0, width: Double($0.1))
        }
    }
    func paintCatalogHeader() {
        NSGraphicsContext.saveGraphicsState()
        let header = R(left - 1, top - 26.5, resultsWidth + 1, 26.5)
        header.clip()
        let plain = paintHeader("library", header)
        var x = left - horizontal
        for (i, entry) in shownColumns.enumerated() {
            let r = R(x, header.minY, CGFloat(entry.width), header.height)
            x = r.maxX
            let id = entry.column.rawValue
            let name = podcast != nil && entry.column == .added ? "Date" : entry.column.name
            headerCell("library", id, name, r)
            hit("sort:" + id, r.intersection(header))
            if plain {
                line(x, header.minY, x, header.maxY, NSColor(0x292938))
                line(x + 1, header.minY + 1, x + 1, header.maxY - 1, NSColor(0xf2f5fb))
            }
            if podcast == nil { hit("col:\(i)", R(x - 3.5, top - 25, 7, 25).intersection(header)) }
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    static func describe(_ name: String, _ text: String, _ x: CGFloat, _ width: CGFloat) -> SkinTheme.State {
        ["name": name, "text": text, "x": Double(x), "width": Double(width)]
    }
    private func describeColumns(_ track: Track) -> [SkinTheme.State] {
        var x = -horizontal
        return shownColumns.map { entry in
            defer { x += CGFloat(entry.width) }
            return Self.describe(entry.column.rawValue, cell(entry.column, track), x, CGFloat(entry.width))
        }
    }
    func paintCatalogRows(_ table: R) {
        guard offset < rows.count else { return }
        let shown = shownColumns
        for i in offset..<min(rows.count, offset + visibleCount) {
            let track = rows[i]
            let y = top + CGFloat(i - offset) * rowHeight
            let row = R(left, y, tableWidth, rowHeight)
            let playing = track.url == app.current?.url && app.status != .stopped
            hit("row\(i)", row)
            let done = paintSong(
                .library, row,
                SkinRow(
                    index: i, track: track, selected: selected.contains(i), playing: playing,
                    hovered: isHovering("row\(i)", i)),
                more: ["columns": describeColumns(track)])
            defer { if dragIndex == i { paintDropLine(R(left, y, tableWidth, 2)) } }
            if done { continue }
            let ink = NSColor.rowInk(selected: selected.contains(i), playing: playing)
            var x = left - horizontal
            for entry in shown {
                let width = CGFloat(entry.width)
                defer { x += width }
                guard x < table.maxX, x + width > table.minX else { continue }
                if entry.column == .rating {
                    paintStars(R(x + 6, y, width - 8, rowHeight), app.catalog.rating(track), ink, "rate:\(i)", clip: table)
                } else {
                    label(cell(entry.column, track), R(x + 6, y, width - 9, rowHeight), 13, ink, role: .list)
                }
            }
        }
    }
    private func paintStars(_ r: R, _ rating: Int, _ ink: NSColor, _ id: String, clip: R) {
        for n in 1...5 {
            let center = P(x: r.minX + 6 + CGFloat(n - 1) * 13, y: r.midY + 0.5)
            guard center.x + 5 < r.maxX + 2 else { break }
            star(center, 5.2, on: n <= rating, ink, dim: 0.26)
            hit("\(id):\(n)", R(center.x - 6.5, r.minY, 13, r.height).intersection(clip))
        }
    }

    func paintPanes() {
        let kinds =
            section == "SHOUTcast"
            ? [("Genre", "genre", "genres"), ("Subgenre", "subgenre", "subgenres")]
            : isTV || paneCount == 1
                ? [("Country", "country", "countries"), ("Category", "category", "categories")]
            : [("Artist", "artist", "artists"), ("Album", "album", "albums")]
        for i in 0..<paneCount {
            let r = paneRect(i)
            let head = R(r.minX - 1, r.minY - 20, r.width + barWidth + 1, 20)
            _ = paintHeader("browser", head)
            label(kinds[i].0, head.insetBy(dx: 7, dy: 0), 12.5, .caseInk, as: "column")
            paintLayoutList(r, "browser")
            paintFrame(r)
            NSGraphicsContext.saveGraphicsState()
            r.clip()
            for n in 0..<paneRows where paneOffset[i] + n <= groups[i].count {
                let index = paneOffset[i] + n
                let row = R(r.minX, r.minY + CGFloat(n) * 19, r.width, 19)
                let name = index == 0 ? nil : groups[i][index - 1]
                let on = chosen[i] == name
                let all = "All (\(groups[i].count) \(groups[i].count == 1 ? kinds[i].1 : kinds[i].2))"
                let text = name.map { $0.isEmpty ? "Unknown" : $0 } ?? all
                let id = "pane\(i):row:\(index)"
                hit(id, row)
                let done = paintLine(
                    .browser, row, text, on: on, hot: hover == id, index: index, more: ["pane": i == 0 ? "artist" : "album"]
                ) { if on { fill(row, .selectedFace) } }
                if !done { label(text, row.insetBy(dx: 6, dy: 0), 13, .rowInk(selected: on), role: .list) }
            }
            NSGraphicsContext.restoreGraphicsState()
            paintBar(paneBar(i), "pane\(i)")
        }
    }
    func paintDetails() {
        guard let track = detailTrack else { return }
        let r = R(left - 1, listBottom + 15.5 - detailHeight + 3, resultsWidth + 1, detailHeight - 3)
        ornament("details", in: r, colors: [.list, .listInk]) {
            paintLayoutList(r, "library")
            outline(r, NSColor(0x191b20))
        }
        let art = R(r.minX + 5, r.minY + 5, r.height - 10, r.height - 10)
        paintArt(track, art)
        let tags = app.catalog.tags(track)
        let ink = NSColor.rowInk(selected: false)
        let x = art.maxX + 9
        let width = r.maxX - x - 8
        label(tags[.title], R(x, r.minY + 4, width, 17), 13.5, ink, bold: true, as: "title")
        label(tags[.artist], R(x, r.minY + 20, width, 16), 12.5, ink.withAlphaComponent(0.9), role: .list, as: "artist")
        let more = [tags[.album], tags[.year]].filter { !$0.isEmpty }.joined(separator: ", ")
        let stars = width > 170 || more.isEmpty
        if stars {
            paintStars(R(x - 1, r.minY + 36, 70, 17), app.catalog.rating(track), ink, "rate:-1", clip: r)
        }
        let start = stars ? x + 74 : x
        label(more, R(start, r.minY + 36, r.maxX - start - 6, 17), 12, ink.withAlphaComponent(0.75), role: .list, as: "album")
        hit("details", art)
    }

    func scrollPart(_ event: NSEvent) -> Bool {
        let p = point(event)
        let precise = event.hasPreciseScrollingDeltas
        if sidebarRect.contains(p) {
            treeOffset = max(0, treeOffset - event.scrollingDeltaY * (precise ? 1 : 20))
            needsDisplay = true
            return true
        }
        guard paneHeight > 0 else { return false }
        for i in 0...1 where paneRect(i).insetBy(dx: -2, dy: -20).union(paneRect(i).offsetBy(dx: barWidth, dy: 0)).contains(p) {
            let steps = precise ? event.scrollingDeltaY / 8 : event.scrollingDeltaY
            scrollPane(i, to: CGFloat(paneOffset[i]) - steps.rounded(.awayFromZero))
            return true
        }
        return false
    }
    private func scrollPane(_ i: Int, to position: CGFloat) {
        paneOffset[i] = max(0, min(groups[i].count + 1 - paneRows, Int(position.rounded())))
        needsDisplay = true
    }
    private func pane(_ id: String) -> (index: Int, part: String)? {
        guard id.hasPrefix("pane"), let i = id.dropFirst(4).first?.wholeNumberValue else { return nil }
        return (i, String(id.dropFirst(6)))
    }
    func startPart(_ p: P, _ event: NSEvent) -> Bool {
        if pressed == "tree:thumb" { grab = p.y - treeBar(sidebarRect).thumb.minY }
        if pressed == "tree:scroll" { treeOffset = treeBar(sidebarRect).pageTarget(at: p.y) }
        if let (i, part) = pane(pressed) {
            let bar = paneBar(i)
            if part == "thumb" { grab = p.y - bar.thumb.minY }
            if part == "scroll" { scrollPane(i, to: bar.pageTarget(at: p.y)) }
            return true
        }
        if pressed.hasPrefix("rate:"), let i = Int(pressed.split(separator: ":")[1]), i >= 0, !selected.contains(i) {
            selected = IndexSet(integer: i)
            anchor = i
        }
        return ["tree:", "col:", "rate:", "sort:"].contains(where: pressed.hasPrefix)
    }
    func dragPart(at p: P) -> Bool {
        if pressed == "tree:thumb" {
            treeOffset = treeBar(sidebarRect).dragTarget(at: p.y, grab: grab)
            return true
        }
        if let (i, part) = pane(pressed) {
            if part == "thumb" { scrollPane(i, to: paneBar(i).dragTarget(at: p.y, grab: grab)) }
            return true
        }
        if pressed.hasPrefix("col:"), let i = Int(pressed.dropFirst(4)), app.catalog.store.columns.indices.contains(i) {
            let start = app.catalog.store.columns[..<i].reduce(left - horizontal) { $0 + CGFloat($1.width) }
            app.catalog.store.columns[i].width = Double(max(36, p.x - start))
            return true
        }
        return ["tree:", "rate:", "sort:"].contains(where: pressed.hasPrefix)
    }
    func clickPart(_ id: String, _ event: NSEvent) -> Bool {
        if let (i, part) = pane(id) {
            if part.hasPrefix("row:"), let index = Int(part.dropFirst(4)), index <= groups[i].count {
                let name = index == 0 ? nil : groups[i][index - 1]
                chosen[i] = name
                if i == 0 {
                    chosen[1] = nil
                    paneOffset[1] = 0
                }
                selected = []
                offset = 0
                let text = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if section == "Radio Browser" {
                    findRadio(text)
                    return true
                }
                if section == "SHOUTcast" {
                    findStations(text)
                    return true
                }
                rebuild()
                if event.clickCount == 2, !rows.isEmpty, !isTV { app.add(rows, replace: true) }
            }
            if part == "up" || part == "down" { scrollPane(i, to: CGFloat(paneOffset[i] + (part == "up" ? -1 : 1))) }
            return true
        }
        if id.hasPrefix("tree:") || id.hasPrefix("col:") { return true }
        if id.hasPrefix("sort:") {
            let column = String(id.dropFirst(5))
            ascending = sortColumn == column ? !ascending : true
            sortColumn = column
            rebuild()
            return true
        }
        if id.hasPrefix("rate:") {
            let parts = id.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2 else { return true }
            let track = parts[0] < 0 ? detailTrack : rows.indices.contains(parts[0]) ? rows[parts[0]] : nil
            if let track { app.catalog.rate([track], app.catalog.rating(track) == parts[1] ? 0 : parts[1]) }
            return true
        }
        if id == "details" {
            if let track = detailTrack { app.showInfo([track]) }
            return true
        }
        return false
    }

    var canReorder: Bool { isQueue || (savedPlaylist != nil && sortColumn.isEmpty && filter.isEmpty) }
    func reorderSaved(_ from: Int, _ to: Int) {
        guard let i = savedPlaylist else { return }
        let track = app.catalog.store.playlists[i].tracks.remove(at: from)
        app.catalog.store.playlists[i].tracks.insert(track, at: to)
        rebuild()
    }
    func removeFromCatalog(_ tracks: [Track]) -> Bool {
        let catalog = app.catalog
        if let i = savedPlaylist {
            for index in selected.map({ queueIndexes[$0] }).sorted(by: >) {
                catalog.store.playlists[i].tracks.remove(at: index)
            }
        } else if section == "Podcasts" {
            guard podcastResults == nil else { return true }
            catalog.store.podcasts.removeAll { podcast in tracks.contains { $0.url == podcast.feed } }
        } else if section == "Top Rated" {
            catalog.rate(tracks, 0)
        } else if !section.hasPrefix("smart:") && podcast == nil {
            return false
        }
        selected = []
        app.refresh()
        return true
    }
    func findPodcasts(_ text: String) {
        lookup?.cancel()
        lookup = nil
        selected = []
        offset = 0
        search.stringValue = text
        guard !text.isEmpty else {
            podcastResults = nil
            rebuild()
            return
        }
        if text.contains("://"), let feed = URL(string: text) {
            app.catalog.subscribe(feed)
            return
        }
        podcastResults = []
        resultMessage = "Searching…"
        rebuild()
        lookup = Task { @MainActor [weak self] in
            let found = try? await app.catalog.searchPodcasts(text)
            guard let self, !Task.isCancelled else { return }
            self.lookup = nil
            self.podcastResults = found ?? []
            self.resultMessage = found == nil ? "Couldn’t reach the podcast directory." : "No podcasts found."
            self.rebuild()
        }
    }
}

extension Surface {
    func paintDropLine(_ r: R) {
        ornament("dropLine", in: r) { fill(r, .white) }
    }
    func paintFrame(_ list: R, _ color: NSColor = NSColor(0x191b20)) {
        let r = list.insetBy(dx: -1, dy: -1)
        ornament("listFrame", in: r) { outline(r, color) }
    }
    func paintHeader(_ id: String, _ r: R) -> Bool {
        let art = SkinTheme.current.paint("header", id, in: r, colors: [.body, .text])
        guard SkinTheme.current.keepsStandard(art, "header", id) else { return false }
        gradient(r, 0xdce0e8, 0xbac0cc)
        outline(r, NSColor(0x292938))
        return true
    }
}
extension LibraryView {
    func headerCell(_ kind: String, _ id: String, _ text: String, _ r: R) {
        let on = sortColumn == id
        let hot = hover == id || hover == "sort:" + id
        let art = SkinTheme.current.paint(
            "headerCell", kind, in: r, down: pressed == id || pressed == "sort:" + id, on: on, hot: hot,
            colors: [.body, .text], ink: .caseInk, state: ["text": text, "column": id, "ascending": on && ascending])
        if art == .own && SkinTheme.current.isScripted("headerCell", kind) { return }
        let theme = SkinTheme.current
        let arrow = "icon." + (ascending ? "sortUp" : "sortDown")
        guard on, theme.hasArt(for: arrow) || theme.hasArt(for: "icon") else {
            label(text + (on ? (ascending ? "  ▲" : "  ▼") : ""), r.insetBy(dx: 6, dy: 0), 13, .caseInk, as: "column", on: on)
            return
        }
        label(text, r.insetBy(dx: 6, dy: 0), 13, .caseInk, as: "column", on: on)
        let font = skinFont(.text, "ArialMT", 13)
        let end = min(r.maxX - 9, r.minX + 14 + ceil((text as NSString).size(withAttributes: [.font: font]).width))
        icon(ascending ? "sortUp" : "sortDown", P(x: end, y: r.midY), 9, on: true, ink: .caseInk) {}
    }
}

func paintArt(_ track: Track, _ r: R) {
    let theme = SkinTheme.current
    let art = app.catalog.art(track)
    let colors: [SkinPart] = [.display, .digits]
    if art == nil, theme.paint("cover", "empty", in: r, colors: colors, track: track) != .none { return }
    if art != nil, theme.isScripted("cover") {
        if theme.paint("cover", in: r, colors: colors, track: track) == .own { return }
    }
    if let image = art {
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    } else {
        fill(r, NSColor(0x142851, .display))
        let ink = NSColor.lcdInk.withAlphaComponent(0.55)
        let unit = r.width / 20
        for x in [7.5, 13.5] {
            NSBezierPath(ovalIn: R(r.minX + (x - 2.6) * unit, r.minY + 12 * unit, 4 * unit, 3 * unit)).paint(ink)
            fill(R(r.minX + (x + 0.6) * unit, r.minY + 5 * unit, 0.9 * unit, 8.5 * unit), ink)
        }
        fill(R(r.minX + 8.1 * unit, r.minY + 4.6 * unit, 6.9 * unit, 1.9 * unit), ink)
    }
    if theme.isScripted("cover") || theme.paint("cover", in: r, colors: colors, track: track) == .none {
        outline(r, NSColor(0x0a1326))
    }
}
