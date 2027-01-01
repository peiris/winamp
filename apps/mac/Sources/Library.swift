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
    var offset = 0 { didSet { loadMore() } }
    var horizontal: CGFloat = 0
    private var queueWidth: CGFloat = 0
    var grab: CGFloat = 0
    private var horizontalThumb = R.zero
    var queueIndexes = [Int]()
    var treeOffset: CGFloat = 0
    var navTarget = ""
    var groups: [[String]] = [[], []]
    var chosen: [String?] = [nil, nil]
    var paneOffset = [0, 0]
    var podcastResults: [Track]?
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
    var radioCountries = [String: String]()
    var shoutcastGenres = [String: [String]]()
    private var servers: [Shoutcast.Station] = []
    private var serverDetails = [URL: String]()
    private var channels: [Track] = []
    var channelInfo = [URL: InternetTV.Channel]()
    private var channelMessage = ""
    var loading = ""
    var lookup: Task<Void, Never>?
    private var nextPage: String?
    private var musicFilter: YouTubeMusic.Filter = .songs
    private var results: [Track]?
    var resultMessage = ""
    private var enqueueResults = false
    private var pendingResult = false
    var showingResults: Bool { section == "YouTube" && results != nil }
    var showingAppleMusicResults: Bool {
        !isQueue && section == AppleMusic.section && app.appleMusic.results != nil
    }
    var filter = ""
    var dragIndex: Int?
    var collapsed: Set = [NetEaseMusic.section]
    let search = PlayerField(frame: .zero)
    let suggestions = SearchSuggestions()
    let additions = PlaylistSearch()
    var searchBar: LibrarySearch {
        let modes = !isQueue && section == "YouTube"
        var bar =
            skinLayout?.part("search").map { LibrarySearch($0.frame, showsModes: modes) }
            ?? LibrarySearch(left: isQueue ? 193 : left, width: w, showsModes: modes)
        if section == "Podcasts" { bar.prompt = "Search podcasts" }
        if section == "SHOUTcast" { bar.prompt = "Search SHOUTcast" }
        if section == "Radio Browser" { bar.prompt = "Search Radio Browser" }
        if filtersInPlace { bar.prompt = "Search \(sectionName)" }
        if isTV { bar.prompt = "Search Internet TV" }
        if isAppleMusic { bar.prompt = "Search Apple Music" }
        if isNetEase { bar.prompt = "Search NetEase Cloud Music" }
        return bar
    }
    private var filtersInPlace: Bool {
        !isQueue && !isAppleMusic && !isNetEase && !["YouTube", "Podcasts", "SHOUTcast", "Radio Browser"].contains(section)
    }
    var rows: [Track] = []
    override var skinWindow: SkinWindow? {
        isQueue ? (expandedHeight == nil ? .playlist : nil) : .library
    }
    private var part: SkinLayout.Part? { skinLayout?.part("list") }
    var barWidth: CGFloat { part?.bar ?? LibraryScrollBar.width }
    var left: CGFloat { part?.frame.minX ?? (isQueue ? 9.5 : sidebar + 13) }
    var listTop: CGFloat { part.map { $0.frame.minY + (isQueue ? 0 : 26.5) } ?? (isQueue ? 48 : 73) }
    var top: CGFloat { listTop + paneHeight }
    var listBottom: CGFloat { (part?.frame.maxY ?? h - Footer.height) - (isQueue ? 0 : 15.5) }
    var rowHeight: CGFloat {
        if let own = SkinTheme.current.heights[isQueue ? .playlist : .library] { return own }
        return (isQueue ? part?.row : nil) ?? (isQueue ? 16.0 : 19)
    }
    var tableRect: R { R(left, top, tableWidth, listBottom - detailHeight - top) }
    var visibleCount: Int { max(1, Int((tableRect.height - 1) / rowHeight)) }
    var maxOffset: Int { max(0, rows.count - visibleCount) }
    var tableWidth: CGFloat { max(1, (part?.frame.maxX ?? w - 9.5) - barWidth - left) }
    var resultsWidth: CGFloat { tableWidth + barWidth }
    private var verticalBar: LibraryScrollBar {
        LibraryScrollBar(
            viewport: tableRect, page: CGFloat(visibleCount), maximum: CGFloat(maxOffset),
            position: CGFloat(offset), width: barWidth, arrows: part?.arrows ?? true)
    }
    var columns: CGFloat {
        if isCatalog { return max(tableWidth, shownColumns.reduce(0) { $0 + CGFloat($1.width) }) }
        return showingResults ? tableWidth : max(tableWidth, isQueue ? queueWidth : 1002)
    }
    var titleWidth: CGFloat {
        showingResults ? tableWidth - 84 : min(floor(columns * split), max(min(252, tableWidth), tableWidth - 144))
    }
    var divider: CGFloat { left + titleWidth - horizontal }
    var selectedTracks: [Track] { selected.compactMap { rows.indices.contains($0) ? rows[$0] : nil } }
    init(queue: Bool) {
        isQueue = queue
        super.init(frame: .zero)
        search.delegate = self
        search.target = self
        search.action = #selector(submit)
        search.setAccessibilityLabel(LibrarySearch.prompt)
        search.setAccessibilityPlaceholderValue(LibrarySearch.prompt)
        addSubview(search)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        search.isHidden = expandedHeight != nil || skinLayout != nil && skinLayout?.part("search") == nil
        search.frame = searchBar.editor
    }
    func controlTextDidChange(_ notification: Notification) {
        setNeedsDisplay(searchBar.bounds)
        if isQueue {
            additions.update(in: self)
        } else if section == "YouTube" {
            suggestions.update(in: self)
        }
    }
    func controlTextDidEndEditing(_ notification: Notification) {
        setNeedsDisplay(searchBar.bounds)
        guard !suggestions.items.isEmpty || additions.isOpen else {
            suggestions.dismiss(in: self)
            additions.dismiss(in: self)
            return
        }
        // NSWindow ends editing before sending mouseDown. Let that event
        // identify a pressed suggestion before deciding whether to dismiss.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.search.currentEditor() == nil,
                self.suggestions.index(for: self.pressed) == nil, self.additions.index(for: self.pressed) == nil
            else { return }
            self.suggestions.dismiss(in: self)
            self.additions.dismiss(in: self)
        }
    }
    func controlTextDidBeginEditing(_ notification: Notification) {
        styleSearchEditor()
    }
    func styleSearchEditor() {
        search.font = skinFont(.text, "ArialMT", 13)
        search.textColor = .lcdInk
        search.styleEditor()
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        if isQueue { return additions.handle(selector, in: self) }
        if suggestions.handle(selector, in: self) { return true }
        // Return moves keyboard navigation to the results. AppKit's normal
        // single-line field action would select the query again after submission.
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        submit()
        return true
    }
    private func clearSearch() {
        suggestions.dismiss(in: self)
        additions.dismiss(in: self)
        search.stringValue = ""
        if section == "Podcasts" { findPodcasts("") }
        if section == "SHOUTcast" { findStations("") }
        if section == "Radio Browser" { findRadio("") }
        if filtersInPlace { findChannels("") }
        if isAppleMusic { findAppleMusic("") }
        if isNetEase { findNetEase("") }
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
        if isQueue {
            window?.makeFirstResponder(search)
            additions.submit(in: self)
            return
        }
        suggestions.dismiss(in: self)
        let text = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if section == "Podcasts" {
            window?.makeFirstResponder(text.isEmpty ? search : self)
            findPodcasts(text)
            return
        }
        if section == "SHOUTcast" {
            window?.makeFirstResponder(text.isEmpty ? search : self)
            findStations(text)
            return
        }
        if section == "Radio Browser", Track.link(text) == nil {
            window?.makeFirstResponder(text.isEmpty ? search : self)
            findRadio(text)
            return
        }
        if isTV || filtersInPlace && Track.link(text) == nil {
            window?.makeFirstResponder(text.isEmpty ? search : self)
            findChannels(text)
            return
        }
        if isAppleMusic, Track.link(text) == nil {
            window?.makeFirstResponder(text.isEmpty ? search : self)
            findAppleMusic(text)
            return
        }
        if isNetEase, Track.link(text) == nil {
            window?.makeFirstResponder(text.isEmpty ? search : self)
            findNetEase(text)
            return
        }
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
        nextPage = nil
        pendingResult = false
        enqueueResults = false
        selected = []
    }
    func findMusic(_ text: String, enqueue: Bool) {
        lookup?.cancel()
        results = []
        nextPage = nil
        enqueueResults = enqueue
        resultMessage = "Searching YouTube…"
        search.stringValue = text
        choose("YouTube", focusSearch: false)
        window?.makeFirstResponder(self)
        let filter = musicFilter
        lookup = Task { @MainActor [weak self] in
            do {
                try Task.checkCancellation()
                let page = try await app.music.search(text, filter: filter)
                guard let self, !Task.isCancelled else { return }
                self.lookup = nil
                self.nextPage = page.next
                self.showResults(page.items)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.resultMessage = error.localizedDescription
                self.rebuild()
            }
        }
    }
    private func loadMore() {
        if isAppleMusic {
            loadMoreAppleMusic()
            return
        }
        if isNetEase {
            loadMoreNetEase()
            return
        }
        guard showingResults, filter.isEmpty, lookup == nil, let token = nextPage,
            offset + 2 * visibleCount > rows.count
        else { return }
        lookup = Task { @MainActor [weak self] in
            let page = try? await app.music.moreResults(token)
            guard let self, !Task.isCancelled else { return }
            self.lookup = nil
            guard let page else { return }
            var seen = Set((self.results ?? []).map(\.url))
            let fresh = page.items.filter { seen.insert($0.url).inserted }
            self.nextPage = fresh.isEmpty ? nil : page.next
            self.results?.append(contentsOf: fresh)
            self.rebuild()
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
    func select(_ track: Track) {
        if let i = rows.firstIndex(where: { $0.url == track.url }) { reveal(i) }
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
            case "SHOUTcast": rows = servers.map(\.track)
            case InternetTV.section: rows = channels
            case "Recently Played": rows = p.recent
            case "Recently Added": rows = p.library.reversed()
            case "Never Played": rows = p.library.filter { p.counts[$0.location] == nil }
            case "Most Played":
                rows = p.recent.sorted {
                    p.counts[$0.location, default: 0] > p.counts[$1.location, default: 0]
                }
            case "YouTube": rows = results ?? p.recent.filter { $0.youtube != nil }
            case "Offline": rows = p.library.filter { !$0.url.isFileURL }.reversed()
            case "Audio", "Local Library": rows = p.library
            default: rows = catalogRows()
            }
            if paneHeight > 0 { browse() }
            // Sorting or filtering must preserve the identity of duplicate queue entries.
            var indexes = Array(rows.indices)
            for word in filter.split(separator: " ") {
                indexes.removeAll {
                    !rows[$0].title.localizedCaseInsensitiveContains(word)
                        && !detail(rows[$0]).localizedCaseInsensitiveContains(word)
                        && !(isCatalog && app.catalog.tags(rows[$0]).values.values.contains {
                            $0.localizedCaseInsensitiveContains(word)
                        })
                }
            }
            if isCatalog, let column = Column(rawValue: sortColumn) {
                indexes = sorted(indexes, by: column)
            } else if !sortColumn.isEmpty {
                indexes.sort { a, b in
                    if showingResults && sortColumn == "location" {
                        let first = rows[a].duration ?? 0
                        let second = rows[b].duration ?? 0
                        return ascending ? first < second : first > second
                    }
                    let first = sortColumn == "title" ? rows[a].title : detail(rows[a])
                    let second = sortColumn == "title" ? rows[b].title : detail(rows[b])
                    return first.localizedStandardCompare(second)
                        == (ascending ? .orderedAscending : .orderedDescending)
                }
            }
            queueIndexes = section == "Playlists" || savedPlaylist != nil ? indexes : []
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
        if name == NetEaseMusic.signIn {
            app.netease.showSignIn()
            return
        }
        selected = []
        offset = 0
        horizontal = 0
        anchor = 0
        filter = ""
        sortColumn = ""
        if section != name {
            chosen = [nil, nil]
            paneOffset = [0, 0]
            podcastResults = nil
            app.appleMusic.clearResults()
            app.netease.clearResults()
        }
        let entered = section != name
        section = name
        if isNetEase { collapsed.remove(NetEaseMusic.section) }
        revealSection()
        if name != "YouTube" {
            resetMusic()
            musicFilter = .songs
        }
        needsLayout = true
        layoutSubtreeIfNeeded()
        if isAppleMusic { app.appleMusic.open() }
        if isNetEase { app.netease.open(name) }
        if name == "Radio Browser" && (entered || stations.isEmpty) { findRadio("") }
        if name == "SHOUTcast" && (entered || servers.isEmpty) { findStations("") }
        if name == InternetTV.section && channels.isEmpty { loadChannels() }
        if name == "YouTube" && focusSearch { window?.makeFirstResponder(search) }
        rebuild()
    }
    func findRadio(_ text: String) {
        lookup?.cancel()
        stations = []
        loading = text.isEmpty ? "Loading the station directory…" : "Searching Radio Browser…"
        selected = []
        offset = 0
        rebuild()
        let picked = chosen[0]
        lookup = Task { @MainActor [weak self] in
            var found: [Track]?
            var top = false
            for server in ["de1", "de2", "at1"] {
                let base = "https://\(server).api.radio-browser.info/json/"
                func read(_ path: String) -> URLRequest? {
                    guard let url = URL(string: base + path) else { return nil }
                    var request = URLRequest(url: url)
                    request.setValue("Winamp/1.0", forHTTPHeaderField: "User-Agent")
                    request.timeoutInterval = 8
                    return request
                }
                if self?.radioCountries.isEmpty == true, let request = read("countries?hidebroken=true") {
                    let countries = (try? await Self.readCountries(request)) ?? [:]
                    guard !Task.isCancelled else { return }
                    self?.radioCountries = countries
                }
                guard let self else { return }
                var searches: [(name: String, country: String)] = []
                if let code = picked.flatMap({ self.radioCountries[$0] }) {
                    searches = [(text, code)]
                } else if let match = Self.country(in: text, of: self.radioCountries) {
                    searches = [(match.rest, match.code), (text, "")]
                } else if !text.isEmpty {
                    searches = [(text, "")]
                }
                top = searches.isEmpty
                var paths = ["stations/topclick/500?hidebroken=true"]
                if !top {
                    paths = searches.map { search in
                        var query = URLComponents()
                        query.queryItems = [
                            URLQueryItem(name: "name", value: search.name),
                            URLQueryItem(name: "countrycode", value: search.country),
                            URLQueryItem(name: "hidebroken", value: "true"), URLQueryItem(name: "order", value: "clickcount"),
                            URLQueryItem(name: "reverse", value: "true"), URLQueryItem(name: "limit", value: "500"),
                        ].filter { $0.value?.isEmpty == false }
                        return "stations/search?" + (query.percentEncodedQuery ?? "")
                    }
                }
                found = nil
                var seen = Set<URL>()
                for path in paths {
                    guard let request = read(path), let list = try? await Self.readStations(request) else { continue }
                    guard !Task.isCancelled else { return }
                    found = (found ?? []) + list.filter { seen.insert($0.url).inserted }
                }
                if found?.isEmpty == false || found != nil && !top { break }
            }
            guard let self else { return }
            self.lookup = nil
            self.stations = found ?? []
            self.loading =
                found == nil || top
                ? "Couldn’t load stations. Click Reload to try again." : "No stations found. Try a different search."
            self.rebuild()
        }
    }
    private static func country(in text: String, of countries: [String: String]) -> (code: String, rest: String)? {
        let words = text.lowercased().split(separator: " ")
        let english = Locale(identifier: "en_US")
        var best: (code: String, range: Range<Int>)?
        for (name, code) in countries {
            let names = [name.hasPrefix("The ") ? String(name.dropFirst(4)) : name, english.localizedString(forRegionCode: code) ?? ""]
            for name in names {
                let parts = name.lowercased().split(separator: " ")
                guard !parts.isEmpty, parts.count <= words.count, parts.count > best?.range.count ?? 0 else { continue }
                for start in 0...(words.count - parts.count) where Array(words[start..<start + parts.count]) == parts {
                    best = (code, start..<start + parts.count)
                    break
                }
            }
        }
        guard let best else { return nil }
        let kept = words.indices.filter { !best.range.contains($0) }.map { words[$0] }
        return (best.code, kept.joined(separator: " "))
    }
    func loadChannels() {
        guard channelMessage != "Loading the channel directory…" else { return }
        channelMessage = "Loading the channel directory…"
        needsDisplay = true
        Task { @MainActor in
            let found = try? await InternetTV.channels()
            channels = found?.list.map(\.track) ?? []
            channelInfo = Dictionary((found?.list ?? []).map { ($0.track.url, $0) }) { first, _ in first }
            InternetTV.headers = found?.headers ?? [:]
            channelMessage = found == nil ? "Couldn’t load channels. Click Reload to try again." : "No channels found."
            rebuild()
        }
    }
    private func findChannels(_ text: String) {
        filter = text
        selected = []
        offset = 0
        rebuild()
    }
    func findStations(_ text: String) {
        lookup?.cancel()
        servers = []
        let genre = chosen[1] ?? chosen[0]
        filter = genre == nil ? "" : text
        resultMessage = text.isEmpty ? "Loading the station directory…" : "Searching SHOUTcast…"
        selected = []
        offset = 0
        rebuild()
        lookup = Task { @MainActor [weak self] in
            let found = try? await Shoutcast.stations(matching: text, genre: genre)
            guard let self, !Task.isCancelled else { return }
            if self.shoutcastGenres.isEmpty {
                self.shoutcastGenres = (try? await Shoutcast.genres()) ?? [:]
                guard !Task.isCancelled else { return }
            }
            self.lookup = nil
            self.servers = found ?? []
            self.serverDetails = Dictionary(self.servers.map { ($0.track.url, $0.details) }) { first, _ in first }
            self.resultMessage =
                found == nil ? "Couldn’t load stations. Click Reload to try again." : "No stations found. Try a different search."
            self.rebuild()
        }
    }
    func searchAppleMusic(_ text: String) {
        search.stringValue = text
        findAppleMusic(text)
        window?.makeFirstResponder(self)
    }
    private func findAppleMusic(_ text: String) {
        lookup?.cancel()
        lookup = nil
        if section != AppleMusic.section { choose(AppleMusic.section) }
        app.appleMusic.clearResults()
        chosen = [nil, nil]
        selected = []
        offset = 0
        sortColumn = ""
        if !text.isEmpty { app.appleMusic.beginSearch() }
        rebuild()
        guard !text.isEmpty else { return }
        lookup = Task { @MainActor [weak self] in
            var message = "No songs found. Try a different search."
            do { try await app.appleMusic.search(text) } catch { message = error.localizedDescription }
            guard let self, !Task.isCancelled else { return }
            self.lookup = nil
            app.appleMusic.endSearch(message)
            self.rebuild()
        }
    }
    private func loadMoreAppleMusic() {
        guard app.appleMusic.hasMore, filter.isEmpty, chosen == [nil, nil], lookup == nil,
            offset + 2 * visibleCount > rows.count
        else { return }
        lookup = Task { @MainActor [weak self] in
            let loaded: Void? = try? await app.appleMusic.loadMore()
            guard let self, !Task.isCancelled else { return }
            self.lookup = nil
            if loaded != nil { self.rebuild() }
        }
    }
    private func findNetEase(_ text: String) {
        lookup?.cancel()
        lookup = nil
        if section != NetEaseMusic.section { choose(NetEaseMusic.section) }
        app.netease.clearResults()
        selected = []
        offset = 0
        sortColumn = ""
        if !text.isEmpty { app.netease.beginSearch() }
        rebuild()
        guard !text.isEmpty else { return }
        lookup = Task { @MainActor [weak self] in
            var message = "No songs found. Try a different search."
            do { try await app.netease.search(text) } catch { message = error.localizedDescription }
            guard let self, !Task.isCancelled else { return }
            self.lookup = nil
            app.netease.endSearch(message)
            self.rebuild()
        }
    }
    private func loadMoreNetEase() {
        guard section == NetEaseMusic.section, app.netease.hasMore, filter.isEmpty, lookup == nil,
            offset + 2 * visibleCount > rows.count
        else { return }
        lookup = Task { @MainActor [weak self] in
            let loaded: Void? = try? await app.netease.loadMore()
            guard let self, !Task.isCancelled else { return }
            self.lookup = nil
            if loaded != nil { self.rebuild() }
        }
    }
    private func detail(_ track: Track) -> String {
        section == "SHOUTcast"
            ? serverDetails[track.url] ?? "" : isTV ? channelInfo[track.url]?.details ?? "" : track.location
    }
    private nonisolated static func readCountries(_ request: URLRequest) async throws -> [String: String] {
        struct Country: Decodable {
            let name: String
            let code: String
            enum CodingKeys: String, CodingKey {
                case name
                case code = "iso_3166_1"
            }
        }
        let (data, _) = try await Download.run(request, limit: 1_000_000)
        return Dictionary(
            try JSONDecoder().decode([Country].self, from: data).filter { !$0.name.isEmpty }.map { ($0.name, $0.code) }
        ) { first, _ in first }
    }
    private nonisolated static func readStations(_ request: URLRequest) async throws -> [Track] {
        struct Station: Decodable {
            let name: String
            let resolvedURL: String
            enum CodingKeys: String, CodingKey {
                case name
                case resolvedURL = "url_resolved"
            }
        }
        let (data, _) = try await Download.run(request, limit: 5_000_000)
        return try JSONDecoder().decode([Station].self, from: data).prefix(500).compactMap { station in
            guard let t = Track.link(station.resolvedURL), t.url.scheme == "https" else { return nil }
            return Track(t.url, title: String(station.name.trimmingCharacters(in: .whitespaces).prefix(200)))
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
        }
        if !search.isHidden { paintSearch() }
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
    override func paintOver() {
        if isQueue { additions.draw(in: self) } else { suggestions.draw(in: self) }
    }
    func paintSearch() { searchBar.draw(in: self, filter: musicFilter) }
    func paintTable() {
        let table = tableRect
        paintLayoutList(table, isQueue ? "playlist" : "library")
        paintFrame(table)
        if isCatalog {
            paintCatalogHeader()
        } else if !isQueue {
            NSGraphicsContext.saveGraphicsState()
            let header = R(left - 1, top - 26.5, resultsWidth + 1, 26.5)
            header.clip()
            let plain = paintHeader("library", header)
            if plain && divider > header.minX && divider < left + tableWidth {
                line(divider, header.minY, divider, header.maxY, NSColor(0x292938))
                line(divider + 1, header.minY + 1, divider + 1, header.maxY - 1, NSColor(0xf2f5fb))
            }
            let names =
                showingResults
                ? [enqueueResults ? "Artist - Title (Enter to enqueue)" : "Artist - Title", "Length"]
                : section == "Bookmarks"
                    ? ["Bookmark Title", "Bookmark Filename/URL"]
                    : section == "SHOUTcast"
                        ? ["Station", "Details"] : isTV ? ["Channel", "Details"] : ["Title", "Filename/URL"]
            let columnsShown = divider < left + tableWidth ? 0...1 : 0...0
            for i in columnsShown {
                let r =
                    i == 0
                    ? R(left - horizontal, header.minY, titleWidth, header.height)
                    : R(divider, header.minY, columns - titleWidth + 17, header.height)
                let id = i == 0 ? "title" : "location"
                headerCell("library", id, names[i], r)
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
                    : isAppleMusic
                        ? (showingAppleMusicResults ? app.appleMusic.searchMessage : app.appleMusic.message)
                    : isNetEase
                        ? app.netease.message(in: section)
                    : section == "Radio Browser"
                        ? loading
                        : section == "SHOUTcast"
                            ? resultMessage
                        : isTV
                            ? channelMessage
                        : section == "YouTube"
                            ? (showingResults
                                ? resultMessage : "Search YouTube")
                            : section == "Podcasts"
                                ? (podcastResults == nil ? "Search for a podcast above" : resultMessage)
                                : "No items in \(sectionName)")
            label(
                prompt, table.insetBy(dx: 9.5, dy: 0), 14.5, .rowInk(selected: false), center: true, as: "empty")
        }
        if isQueue {
            paintQueueRows(table)
        } else if isCatalog {
            paintCatalogRows(table)
        } else if offset < rows.count {
            for i in offset..<min(rows.count, offset + visibleCount) {
                let row = rows[i]
                let y = top + CGFloat(i - offset) * rowHeight
                let r = R(left, y, tableWidth, rowHeight)
                hit("row\(i)", r)
                let done = paintSong(
                    .library, r,
                    SkinRow(
                        index: i, track: row, selected: selected.contains(i), playing: false,
                        hovered: isHovering("row\(i)", i)),
                    more: [
                        "columns": [
                            Self.describe("title", row.title, -horizontal, titleWidth),
                            Self.describe(
                                showingResults ? "length" : "location",
                                showingResults ? row.duration.map(trackTime) ?? "" : detail(row),
                                divider - left, columns - titleWidth),
                        ]
                    ])
                if done { continue }
                let ink = NSColor.rowInk(selected: selected.contains(i))
                label(row.title, R(left + 6 - horizontal, y, titleWidth - 11, rowHeight), 13, ink, role: .list)
                let detail = showingResults ? row.duration.map(trackTime) ?? "—" : detail(row)
                label(detail, R(divider + 6, y, columns - titleWidth - 9.5, rowHeight), 13, ink, role: .list)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        verticalBar.draw(in: self)
        if skinLayout != nil && !isQueue { paintHorizontalScrollBar(table) }
        if paneHeight > 0 { paintPanes() }
        if detailHeight > 0 { paintDetails() }
    }
    func paintSidebar() {
        // Follow the lower edge of the results horizontal scrollbar.
        let own = skinLayout?.part("sidebar")?.frame
        let r = own ?? R(7, 48, sidebar - 7, h - 90)
        paintLayoutList(r, "sidebar")
        paintFrame(r, NSColor(0x151925))
        if own == nil { hit("sidebar", R(sidebar, r.minY, 12, r.height)) }
        let height = treeHeight + 7
        let overflow = height > r.height
        let barWidth: CGFloat = overflow ? 12 : 0
        treeOffset = max(0, min(treeOffset, height - r.height))
        let sidebar = r.maxX - barWidth
        let x0 = r.minX - 7
        var y = r.minY + 3.5 - treeOffset
        NSGraphicsContext.saveGraphicsState()
        r.clip()
        for entry in sidebarLines {
            defer { y += 20 }
            guard y + 19 > r.minY, y < r.maxY else { continue }
            let id = entry.id
            let row = R(x0 + 8.5, y, r.width - 2.5 - barWidth, 19)
            let dropping = pressed.hasPrefix("row") && hover == "nav:" + id
            let child = entry.level > 0
            let closed = collapsed.contains(id)
            // The box of a folding line, and the dotted line under it.
            let box = x0 + (child ? 32.5 : 19)
            hit("nav:" + id, row.intersection(r))
            if entry.folds { hit("fold:" + id, R(box - (child ? 9.5 : 10.5), y, 19, 19).intersection(r)) }
            let done = paintLine(
                .sidebar, row, entry.name, on: section == id || dropping, hot: hover == "nav:" + id,
                more: ["child": child, "level": entry.level, "folds": entry.folds, "open": !closed, "section": id]
            ) {
                if section == id || dropping { fill(row, NSColor(0x577ab4, .selection)) }
            }
            if done { continue }
            func dots(_ x: CGFloat, _ length: CGFloat) {
                for k in stride(from: 0, to: length, by: 2.5) { fill(R(x, y + k, 1, 1), NSColor(0xbbcbea)) }
            }
            if entry.passes, !SkinTheme.current.hasArt(for: "treeLine") { dots(x0 + 19, 19) }
            if child {
                let rail = x0 + (entry.level == 1 ? 19 : 32.5)
                let reach: CGFloat = entry.folds ? 7 : 9.5
                ornament("treeLine", in: R(rail, y, reach, 19), colors: [.listInk], state: ["last": entry.last]) {
                    dots(rail, entry.last ? 9.5 : 19)
                    fill(R(rail, y + 9.5, reach, 1), NSColor(0x9baecb))
                }
            }
            let x = child ? box + (entry.level == 2 ? 13.5 : entry.folds ? 10 : 0) : x0 + (entry.folds ? 29 : 12)
            let ink = NSColor.rowInk(selected: section == id || dropping)
            label(entry.name, R(x, y, sidebar - x, 19), 13, ink, role: .list)
            if entry.folds {
                icon(closed ? "unfold" : "fold", P(x: box, y: y + 9.5), 11, on: !closed, ink: ink) {
                    outline(R(box - 4.5, y + 5, 9.0, 9.0), NSColor(0xdce7fc))
                    line(box - 2.7, y + 9.5, box + 2.5, y + 9.5, ink, 0.9)
                    if closed { line(box, y + 7, box, y + 12, ink, 0.9) }
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        if overflow { paintBar(treeBar(r), "tree") }
    }
    private func paintHorizontalScrollBar(_ r: R) {
        let x = r.maxX
        ornament("scrollTrack", in: R(left, r.maxY, resultsWidth, 15.5), colors: [.list], state: ["across": true]) {
            fill(R(left, r.maxY, resultsWidth, 15.5), NSColor(0x152b59, .list))
        }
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
        additions.dismiss(in: self)
        if touch("wheel", target(point(event)), event) { return }
        if !isQueue && scrollPart(event) { return }
        let steps = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 8 : event.scrollingDeltaY
        if steps != 0 { offset = min(maxOffset, max(0, offset - Int(steps.rounded(.awayFromZero)))) }
        scrollColumns(-event.scrollingDeltaX)
        needsDisplay = true
    }
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if !suggestions.items.isEmpty { suggestions.highlight(hover) }
        if additions.isOpen { additions.highlight(hover) }
    }
    override func mouseDown(with event: NSEvent) {
        // The field's small inset leaves space for the top and bottom glass bevels.
        if !search.isHidden {
            let p = point(event)
            let bar = searchBar
            let id = target(p)
            if suggestions.index(for: id) != nil || additions.index(for: id) != nil {
                pressed = id
                needsDisplay = true
                return
            }
            if id == "results" { return }
            if (id.isEmpty && bar.field.contains(p)) || (bar.clear.contains(p) && search.stringValue.isEmpty)
            {
                pressed = "inactive"
                window?.makeFirstResponder(search)
                return
            }
            suggestions.dismiss(in: self)
            if id != "searchSubmit" { additions.dismiss(in: self) }
        }
        super.mouseDown(with: event)
    }
    override func started(_ p: P, _ event: NSEvent) {
        if startPart(p, event) { return }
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
        if dragPart(at: p) { return }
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
            if pressed.hasPrefix("row") && !isQueue {
                let id = target(p)
                hover = id.hasPrefix("nav:playlist:") ? id : ""
            }
            if pressed.hasPrefix("row") && canReorder {
                dragIndex = !tableRect.contains(p) && !isQueue ? nil : min(rows.count - 1, max(0, offset + Int((p.y - top) / rowHeight)))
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
        if !isQueue && pressed.hasPrefix("row"), case let id = target(point(event)),
            id.hasPrefix("nav:playlist:")
        {
            app.catalog.add(selectedTracks, to: String(id.dropFirst(13)))
            pressed = ""
            hover = ""
            dragIndex = nil
            return
        }
        if let dest = dragIndex, let source = Int(pressed.dropFirst(3)), dest != source,
            rows.indices.contains(source), rows.indices.contains(dest)
        {
            if isQueue { app.reorder(source, dest) } else { reorderSaved(source, dest) }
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
        if let i = additions.index(for: id) {
            additions.choose(i, in: self, play: event.clickCount == 2)
            window?.makeFirstResponder(search)
            search.currentEditor()?.selectedRange = NSRange(location: search.stringValue.utf16.count, length: 0)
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
        if clickPart(id, event) { return }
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
        additions.dismiss(in: self)
        window?.makeKey()
        var id = target(point(event))
        if id.hasPrefix("item:") { id = "row" + id.split(separator: ":")[1] }
        if id.hasPrefix("row"), let i = Int(id.dropFirst(3)) {
            if !selected.contains(i) { reveal(i) }
            app.popup.open("Rows", in: self, at: point(event))
        } else if id.hasPrefix("nav:") {
            navTarget = String(id.dropFirst(4))
            app.popup.open("Nav", in: self, at: point(event))
        } else if isCatalog && (id.hasPrefix("sort:") || id.hasPrefix("col:")) {
            app.popup.open("Columns", in: self, at: point(event))
        } else {
            super.rightMouseDown(with: event)
        }
    }
    func perform(_ command: String) {
        let tracks = selectedTracks
        switch command {
        case "playSelection":
            if section == "Podcasts" {
                if let feed = tracks.first?.url { app.catalog.subscribe(feed) }
            } else if tracks.count == 1, plays(all: section), let i = selected.first {
                let list = rows
                app.stop()
                app.prefs.queue.tracks = list
                app.playAt(i)
            } else if cueResults(explicit: true) {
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
            if !tracks.isEmpty && section != "Podcasts" { app.add(tracks, replace: false) }
        case "bookmark": for track in tracks { app.bookmark(track) }
        case "remove":
            if isQueue {
                app.removeQueue(selected)
            } else if showingResults {
                results?.removeAll { tracks.contains($0) }
            } else if section == "Playlists" {
                app.removeQueue(IndexSet(selected.map { queueIndexes[$0] }))
            } else if isDirectory {
                return
            } else if removeFromCatalog(tracks) {
                break
            } else if section == "Bookmarks" {
                app.prefs.bookmarks.removeAll { tracks.contains($0) }
            } else if ["Most Played", "Recently Played", "YouTube"].contains(section) {
                app.prefs.recent.removeAll { tracks.contains($0) }
            } else {
                app.prefs.library.removeAll { tracks.contains($0) }
                tracks.forEach(app.offline.remove)
            }
            selected = []
            app.refresh()
        case "edit": if let t = tracks.first { app.edit(t) }
        case "filter":
            if filter.isEmpty {
                filter = app.prompt("Filter \(sectionName)", placeholder: "Title or URL") ?? ""
            } else {
                filter = ""
            }
            selected = []
            offset = 0
            rebuild()
        case "reload":
            if isAppleMusic {
                let text = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { findAppleMusic(text) }
                app.appleMusic.load()
            } else if isNetEase {
                let text = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if section == NetEaseMusic.section, !text.isEmpty { findNetEase(text) }
                app.netease.reload(section)
                rebuild()
            } else if section == "SHOUTcast" {
                findStations(search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
            } else if isTV {
                loadChannels()
            } else {
                findRadio(search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        default: break
        }
    }
}
