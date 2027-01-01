import AVFoundation
import AppKit
import CryptoKit

struct Song: Codable {
    var tags = Tags()
    var modified: Double?
    var duration: Double?
    var loudness: Double?
    var peak: Double?
    var rating: Int?
    var added: Double?
    var played: Double?
    var position: Double?
}

struct SavedPlaylist: Codable {
    var id = UUID().uuidString
    var name: String
    var tracks: [Track]
}

struct ColumnWidth: Codable, Equatable {
    var column: Column
    var width: Double
}

enum Column: String, Codable, CaseIterable {
    case title, artist, album, length, rating, genre, year, number, plays, played, added, file

    var name: String {
        switch self {
        case .number: return "Track #"
        case .plays: return "Play Count"
        case .played: return "Last Played"
        case .added: return "Date Added"
        case .file: return "Filename/URL"
        default: return rawValue.capitalized
        }
    }
    var width: Double {
        switch self {
        case .title: return 176
        case .artist, .album: return 118
        case .length, .year: return 54
        case .number: return 58
        case .rating, .plays: return 80
        case .genre, .played, .added: return 92
        case .file: return 320
        }
    }
}

final class Catalog {
    struct Store: Codable {
        var songs: [String: Song] = [:]
        var playlists: [SavedPlaylist] = []
        var smart: [SmartList] = SmartList.starters
        var folders: [String] = []
        var podcasts: [Podcast] = []
        var columns = [Column.title, .artist, .album, .length, .rating].map {
            ColumnWidth(column: $0, width: $0.width)
        }
        var browsing = true
        var details = true
        var appleMusic: Bool?
        var netease: NetEaseAccount?
    }
    var store = Store() { didSet { changed = true } }
    private var changed = false
    private let work = DispatchQueue(label: "catalog", qos: .utility)
    private let levels = DispatchQueue(label: "levels", qos: .utility)
    private var measuring = Set<String>()
    private var described: [String: (title: String, tags: Tags)] = [:]
    private let pictures = NSCache<NSString, NSImage>()
    private var pictureRequests = [String: Date]()
    private var stream: FSEventStreamRef?

    private var folder: URL { app.settingsURL.deletingLastPathComponent() }
    private var file: URL { folder.appendingPathComponent("Catalog.json") }

    func load() {
        guard !app.testing else { return }
        if let data = try? Data(contentsOf: file) {
            if let saved = try? JSONDecoder.saved.decode(Store.self, from: data) {
                store = saved
            } else {
                let copy = folder.appendingPathComponent("Catalog-unreadable.json")
                try? FileManager.default.removeItem(at: copy)
                try? FileManager.default.moveItem(at: file, to: copy)
            }
        }
        changed = false
        noteAdditions()
        scan()
        watch()
        refreshPodcasts()
        if store.appleMusic == true { app.appleMusic.open() }
        app.netease.restore()
    }
    func save() throws {
        guard changed else { return }
        try JSONEncoder.saved.encode(store).write(to: file, options: .atomic)
        changed = false
    }

    func song(_ track: Track) -> Song { store.songs[track.location] ?? app.appleMusic.song(track) ?? Song() }
    func update(_ track: Track, _ change: (inout Song) -> Void) {
        var song = song(track)
        change(&song)
        store.songs[track.location] = song
        described[track.location] = nil
    }
    func forgetNames() { described = [:] }
    func rating(_ track: Track) -> Int { song(track).rating ?? 0 }
    func rate(_ tracks: [Track], _ stars: Int) {
        for track in tracks { update(track) { $0.rating = stars == 0 ? nil : stars } }
        app.refresh()
    }
    func duration(_ track: Track) -> Double? { track.duration ?? song(track).duration }

    // Streams and untagged files are usually named "Artist - Title", sometimes after a track number.
    func tags(_ track: Track) -> Tags {
        let key = track.location
        if let known = described[key], known.title == track.title { return known.tags }
        var tags = song(track).tags
        if tags[.title].isEmpty {
            var parts = track.title.components(separatedBy: " - ")
            if parts.count > 1, parts[0].count < 4, Int(parts[0]) != nil {
                tags[.track] = tags[.track].isEmpty ? parts[0] : tags[.track]
                parts.removeFirst()
            }
            if parts.count > 1, tags[.artist].isEmpty { tags[.artist] = parts.removeFirst() }
            tags[.title] = parts.joined(separator: " - ")
        }
        if tags[.album].isEmpty, let album = track.album { tags[.album] = album }
        if tags[.artist].isEmpty, let show = podcast(owning: track) { tags[.artist] = show.title }
        described[key] = (track.title, tags)
        return tags
    }
    func artist(_ track: Track) -> String {
        let tags = tags(track)
        return tags[.albumArtist].isEmpty ? tags[.artist] : tags[.albumArtist]
    }

    func noteAdditions() {
        let now = Date().timeIntervalSince1970
        for track in app.prefs.library where store.songs[track.location]?.added == nil {
            update(track) { $0.added = $0.added ?? now }
        }
    }

    func scan() {
        guard !app.testing else { return }
        var seen = Set<URL>()
        let files = (app.prefs.library + app.prefs.queue.tracks).map(\.url).filter {
            $0.isFileURL && seen.insert($0).inserted
        }
        let known = store.songs.compactMapValues(\.modified)
        work.async { [weak self] in
            var batch: [(URL, Song)] = []
            func deliver() {
                let ready = batch
                batch = []
                DispatchQueue.main.async { self?.accept(ready) }
            }
            for url in files {
                let key = Track(url).location
                guard url.isRegularFile,
                    let date = try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date,
                    known[key] != date.timeIntervalSince1970
                else { continue }
                var song = Song()
                song.modified = date.timeIntervalSince1970
                autoreleasepool {
                    if let file = try? TagFile(url) { song.tags = file.tags }
                    if let details = Sound.details(url) {
                        song.duration = details.duration
                        for (name, value) in details.tags?.values ?? [:] where song.tags.values[name] == nil {
                            song.tags.values[name] = value
                        }
                    }
                    // The file's own details name the album, and the sheet names its songs.
                    if url.range != nil {
                        for field in [TagField.title, .artist, .track] { song.tags[field] = "" }
                    }
                }
                batch.append((url, song))
                if batch.count == 50 { deliver() }
            }
            if !batch.isEmpty { deliver() }
            DispatchQueue.main.async { self?.measureAll() }
        }
    }
    private func accept(_ found: [(URL, Song)]) {
        var fresh: [URL: (old: String, song: Song)] = [:]
        for (url, song) in found {
            let track = Track(url)
            let before = displayTitle(url)
            update(track) {
                $0.tags = song.tags
                $0.modified = song.modified
                $0.duration = song.duration
                $0.rating = $0.rating ?? song.tags.rating
                $0.loudness = nil
            }
            fresh[url] = (before, song)
        }
        retitle(fresh)
    }
    private func displayTitle(_ url: URL) -> String {
        let plain = Track(url).title
        guard let tags = store.songs[Track(url).location]?.tags, !tags[.title].isEmpty else { return plain }
        return tags[.artist].isEmpty ? tags[.title] : tags[.artist] + " - " + tags[.title]
    }
    // A title that someone typed or a playlist supplied stays as it is.
    private func retitle(_ fresh: [URL: (old: String, song: Song)]) {
        func change(_ tracks: inout [Track]) {
            for i in tracks.indices {
                guard let (old, song) = fresh[tracks[i].url] else { continue }
                if tracks[i].title == old || tracks[i].title == Track(tracks[i].url).title {
                    tracks[i].title = displayTitle(tracks[i].url)
                }
                tracks[i].duration = tracks[i].duration ?? song.duration
            }
        }
        change(&app.prefs.library)
        change(&app.prefs.queue.tracks)
        change(&app.prefs.recent)
        change(&app.prefs.bookmarks)
        for i in store.playlists.indices { change(&store.playlists[i].tracks) }
        app.refresh()
    }

    func edit(_ tracks: [Track], _ changes: [TagField: String]) -> [String] {
        var problems = [String]()
        for track in tracks {
            if track.url.isFileURL, track.url.fragment == nil {
                do {
                    let old = displayTitle(track.url)
                    try TagFile(track.url).save(changes)
                    let date = try FileManager.default.attributesOfItem(atPath: track.url.path)[.modificationDate] as? Date
                    let written = try TagFile(track.url).tags
                    update(track) {
                        $0.tags = written
                        $0.modified = date?.timeIntervalSince1970
                    }
                    retitle([track.url: (old, song(track))])
                } catch { problems.append(track.url.lastPathComponent + ": " + error.localizedDescription) }
            } else {
                var tags = tags(track)
                for (field, value) in changes { tags[field] = value }
                update(track) { $0.tags = tags }
                let title = tags[.artist].isEmpty ? tags[.title] : tags[.artist] + " - " + tags[.title]
                if !title.isEmpty { rename(track, title) }
            }
        }
        app.refresh()
        return problems
    }
    private func rename(_ track: Track, _ title: String) {
        func change(_ tracks: inout [Track]) {
            for i in tracks.indices where tracks[i].url == track.url { tracks[i].title = title }
        }
        change(&app.prefs.library)
        change(&app.prefs.queue.tracks)
        change(&app.prefs.recent)
        for i in store.playlists.indices { change(&store.playlists[i].tracks) }
    }

    func artFile(_ track: Track) -> URL {
        let name = SHA256.hash(data: Data(track.location.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent("Art/" + name + ".jpg")
    }
    func showArt(_ image: NSImage, for track: Track) { pictures.setObject(image, forKey: track.location as NSString) }
    func forgetArt(_ track: Track) {
        pictures.removeObject(forKey: track.location as NSString)
        pictureRequests[track.location] = nil
    }
    func art(_ track: Track) -> NSImage? {
        let key = track.location
        if let image = pictures.object(forKey: key as NSString) { return image }
        // The system empties this cache when it likes, and a download can fail, so ask again after a while.
        guard !app.testing, -(pictureRequests[key]?.timeIntervalSinceNow ?? -.infinity) > 15 else { return nil }
        pictureRequests[key] = Date()
        let saved = artFile(track)
        // Not every video has the large one.
        let remote =
            track.youtube?.video.map { id in
                ["hq720", "hqdefault"].compactMap { URL(string: "https://i.ytimg.com/vi/\(id)/\($0).jpg") }
            } ?? [app.appleMusic.cover(track) ?? podcast(owning: track)?.image].compactMap { $0 }
        let url = track.url
        let song = track.netease
        Task.detached { [weak self] in
            var data = try? Data(contentsOf: saved)
            var remote = remote
            if data == nil, let song, let cover = await app.netease.cover(of: song) { remote = [cover] }
            if data == nil, url.isFileURL {
                data = (try? TagFile(url))?.art ?? Self.folderPicture(url)
            } else if data == nil {
                for address in remote where data == nil {
                    data = try? await Download.data(from: address, limit: 20_000_000)
                    if data.flatMap(NSImage.init(data:)) == nil { data = nil }
                }
                if let found = data {
                    try? FileManager.default.createDirectory(
                        at: saved.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? found.write(to: saved)
                }
            }
            guard let data, let image = Self.square(data) else { return }
            await MainActor.run { [weak self] in
                self?.pictures.setObject(image, forKey: key as NSString)
                for window in NSApp.windows where window.isVisible { window.contentView?.needsDisplay = true }
                app.notifier.refresh()
                NSApp.modalWindow?.contentView?.needsDisplay = true
            }
        }
        return nil
    }
    private static func folderPicture(_ song: URL) -> Data? {
        let folder = song.deletingLastPathComponent()
        for name in ["cover", "folder", "front", "album"] {
            for type in ["jpg", "jpeg", "png"] {
                if let data = try? Data(contentsOf: folder.appendingPathComponent(name + "." + type)) { return data }
            }
        }
        return nil
    }
    // YouTube thumbnails are 480 by 360 with black bars above and below a wide picture.
    private static func square(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1100,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                ] as CFDictionary)
        else { return nil }
        let barred = image.width == 480 && image.height == 360
        let side = min(image.width, barred ? 270 : image.height)
        let crop = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
        return image.cropping(to: crop).map { NSImage(cgImage: $0, size: NSSize(width: side, height: side)) }
    }

    // Only runs when someone asks for it, because it sends the artist and title to Apple.
    func findDetails(_ track: Track) async throws -> (values: [TagField: String], art: Data?) {
        let tags = tags(track)
        let words = [tags[.artist], tags[.title]].filter { !$0.isEmpty }.joined(separator: " ")
            .replacing(/\s*[\(\[][^\)\]]*(official|video|audio|lyric|remaster)[^\)\]]*[\)\]]/.ignoresCase(), with: "")
        struct Reply: Decodable {
            struct Item: Decodable {
                let artistName: String?, trackName: String?, collectionName: String?
                let primaryGenreName: String?, releaseDate: String?, artworkUrl100: String?
                let trackNumber: Int?, trackCount: Int?
            }
            let results: [Item]
        }
        let reply: Reply = try await itunes(["entity": "song", "limit": "10", "term": words])
        func plain(_ text: String?) -> String {
            (text ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
        }
        let artist = plain(tags[.artist])
        guard
            let item = reply.results.first(where: {
                let name = plain($0.artistName)
                return artist.isEmpty || name.contains(artist) || artist.contains(name)
            })
        else { throw TagFailure("Nothing was found for “\(words)”.") }
        var values: [TagField: String] = [:]
        values[.album] = item.collectionName
        values[.genre] = item.primaryGenreName
        values[.year] = item.releaseDate.map { String($0.prefix(4)) }
        if let number = item.trackNumber {
            values[.track] = String(number) + (item.trackCount.map { "/\($0)" } ?? "")
        }
        var art: Data?
        if let small = item.artworkUrl100,
            let url = URL(string: small.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
        {
            art = try? await Download.data(from: url, limit: 20_000_000)
        }
        return (values, art)
    }
    func itunes<Reply: Decodable>(_ query: [String: String]) async throws -> Reply {
        var address = URLComponents(string: "https://itunes.apple.com/search")!
        address.queryItems = query.map { URLQueryItem(name: $0, value: $1) }
        let data = try await Download.data(from: address.url!, limit: 5_000_000)
        return try JSONDecoder().decode(Reply.self, from: data)
    }

    func addFolder(_ url: URL) {
        guard !store.folders.contains(url.path) else { return }
        store.folders.append(url.path)
        watch()
        app.flash("Watching " + url.lastPathComponent)
    }
    func removeFolder(_ path: String) {
        store.folders.removeAll { $0 == path }
        watch()
    }
    private func watch() {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        stream = nil
        guard !app.testing, !store.folders.isEmpty else { return }
        let callback: FSEventStreamCallback = { _, _, _, _, _, _ in app.catalog.rescan() }
        if let fresh = FSEventStreamCreate(
            nil, callback, nil, store.folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 2,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents))
        {
            FSEventStreamSetDispatchQueue(fresh, .main)
            FSEventStreamStart(fresh)
            stream = fresh
        }
        rescan()
    }
    func rescan() {
        let folders = store.folders
        work.async {
            // An unplugged drive is not the same as deleted music.
            let present = folders.filter { FileManager.default.fileExists(atPath: $0) }
            let files = present.flatMap { Playlist.read(URL(fileURLWithPath: $0, isDirectory: true)) }
            DispatchQueue.main.async { self.merge(files, from: present) }
        }
    }
    private func merge(_ files: [Track], from folders: [String]) {
        let found = Set(files.map(\.location))
        let known = Set(app.prefs.library.map(\.location))
        app.prefs.library.removeAll { track in
            track.url.isFileURL && !found.contains(track.location)
                && folders.contains { track.location.hasPrefix($0 + "/") }
                && !FileManager.default.fileExists(atPath: track.url.path)
        }
        let copies = app.offline.folder.path + "/"
        let fresh = files.filter { !known.contains($0.location) && !$0.location.hasPrefix(copies) }
        app.prefs.library += fresh
        noteAdditions()
        if !fresh.isEmpty { app.flash("Added \(fresh.count) \(fresh.count == 1 ? "song" : "songs")", seconds: 3) }
        app.refresh()
        scan()
    }

    // Replay Gain tags aim for -18 LUFS. Current music and YouTube are near -14, so aim there.
    func levelling(_ track: Track) -> Double {
        guard app.prefs.evenVolume == true else { return 0 }
        let song = song(track)
        guard let gain = song.loudness.map({ -14 - $0 }) ?? song.tags.gain.map({ $0 + 4 }) else {
            measure(track)
            return 0
        }
        let room = song.peak.map { -20 * log10(max($0, 0.0001)) } ?? 0
        return max(-24, min(gain, max(0, room), 12))
    }
    func measure(_ track: Track) {
        guard !app.testing, let file = app.offline.file(for: track), song(track).loudness == nil,
            measuring.insert(track.location).inserted
        else { return }
        levels.async { [weak self] in
            let result = Loudness.measure(file)
            DispatchQueue.main.async {
                guard let self else { return }
                self.measuring.remove(track.location)
                guard let result else { return }
                self.update(track) {
                    $0.loudness = result.loudness
                    $0.peak = result.peak
                }
                if app.current?.location == track.location { app.updateEQ() }
            }
        }
    }
    func measureAll() {
        guard app.prefs.evenVolume == true else { return }
        for track in app.prefs.queue.tracks + app.prefs.library where song(track).tags.gain == nil { measure(track) }
    }

    func add(_ tracks: [Track], to id: String) {
        guard let i = store.playlists.firstIndex(where: { $0.id == id }), !tracks.isEmpty else { return }
        store.playlists[i].tracks += tracks
        app.flash("Added to " + store.playlists[i].name)
        app.refresh()
    }
    @discardableResult func create(_ name: String, _ tracks: [Track]) -> SavedPlaylist {
        let list = SavedPlaylist(name: name, tracks: tracks)
        store.playlists.append(list)
        app.refresh()
        return list
    }
}

struct SmartList: Codable {
    enum Field: String, Codable, CaseIterable {
        case artist, title, album, genre, year, rating, plays, minutes, added, played
        var name: String {
            switch self {
            case .plays: return "Play count"
            case .minutes: return "Length (minutes)"
            case .added: return "Added (days ago)"
            case .played: return "Played (days ago)"
            default: return rawValue.capitalized
            }
        }
        var isText: Bool { [.artist, .title, .album, .genre].contains(self) }
    }
    enum Test: String, Codable, CaseIterable {
        case contains, lacks, equals, atLeast, atMost
        var name: String {
            switch self {
            case .contains: return "contains"
            case .lacks: return "doesn’t contain"
            case .equals: return "is"
            case .atLeast: return "is at least"
            case .atMost: return "is at most"
            }
        }
    }
    struct Rule: Codable {
        var field = Field.artist
        var test = Test.contains
        var value = ""
    }
    var id = UUID().uuidString
    var name: String
    var any = false
    var rules: [Rule]

    static let starters = [
        SmartList(id: "favorites", name: "Favorites", rules: [Rule(field: .rating, test: .atLeast, value: "4")]),
        SmartList(
            id: "forgotten", name: "Not Played Lately", rules: [Rule(field: .played, test: .atLeast, value: "30")]),
    ]

    func matches(_ track: Track, in catalog: Catalog) -> Bool {
        let used = rules.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !used.isEmpty else { return false }
        return any
            ? used.contains { Self.test($0, track, catalog) } : used.allSatisfy { Self.test($0, track, catalog) }
    }
    private static func test(_ rule: Rule, _ track: Track, _ catalog: Catalog) -> Bool {
        let tags = catalog.tags(track)
        let wanted = rule.value.trimmingCharacters(in: .whitespaces)
        if rule.field.isText {
            let text = tags[TagField(rawValue: rule.field.rawValue)!]
            switch rule.test {
            case .lacks: return !text.localizedCaseInsensitiveContains(wanted)
            case .equals: return text.localizedCaseInsensitiveCompare(wanted) == .orderedSame
            default: return text.localizedCaseInsensitiveContains(wanted)
            }
        }
        guard let limit = Double(wanted) else { return false }
        let song = catalog.song(track)
        func age(_ date: Double?) -> Double? { date.map { (Date().timeIntervalSince1970 - $0) / 86400 } }
        let value: Double?
        switch rule.field {
        case .year: value = Double(tags[.year])
        case .rating: value = Double(song.rating ?? 0)
        case .plays: value = Double(app.prefs.counts[track.location] ?? 0)
        case .minutes: value = catalog.duration(track).map { $0 / 60 }
        case .added: value = age(song.added)
        default: value = age(song.played)
        }
        guard let value else { return false }
        switch rule.test {
        case .atMost: return value <= limit
        case .equals: return rule.field == .minutes || rule.field == .added || rule.field == .played ? value.rounded(.towardZero) == limit.rounded(.towardZero) : value == limit
        case .lacks: return value != limit
        default: return value >= limit
        }
    }
}
