import Foundation
import MusicKit
import iTunesLibrary

enum AppleMusicSong: Equatable {
    case catalog(String)
    case library(String)

    init?(_ url: URL) {
        guard url.scheme == "https", url.host?.lowercased() == "music.apple.com" else { return nil }
        let path = url.pathComponents.dropFirst()
        let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "i" }?.value
        guard let id = name ?? (path.contains("song") ? path.last : nil), Int64(id) != nil else { return nil }
        self = path.first == "library" ? .library(id) : .catalog(id)
    }
    static func library(_ item: ITLibMediaItem) -> URL {
        URL(string: "https://music.apple.com/library/song/\(item.persistentID.int64Value)")!
    }
}

extension Track {
    var appleMusic: AppleMusicSong? { AppleMusicSong(url) }
}

final class AppleMusic {
    static let section = "Apple Music"

    struct List {
        let id: String
        let name: String
        let tracks: [Track]
    }
    private struct Contents {
        var tracks: [Track] = []
        var lists: [List] = []
        var songs: [String: Song] = [:]
    }

    private var contents = Contents()
    private(set) var message = ""
    private var isLoading = false
    private var isOpen = false

    var lists: [List] { contents.lists }
    func owns(_ section: String) -> Bool { section == Self.section || section.hasPrefix("music:") }
    func tracks(in section: String) -> [Track] {
        section == Self.section ? results ?? contents.tracks : contents.lists.first { $0.id == section }?.tracks ?? []
    }
    func song(_ track: Track) -> Song? { contents.songs[track.location] ?? found[track.location] }

    // macOS asks for permission on the first read, so that waits until someone opens the section.
    func open() {
        guard !isOpen else { return }
        isOpen = true
        load()
    }
    // ITLibraryDidChange can't drive this, because reading the library posts it too.
    func update() { if isOpen { load() } }
    func load() {
        guard !app.testing, !isLoading else { return }
        isLoading = true
        if contents.tracks.isEmpty { message = "Loading your Music library…" }
        Task { @MainActor in
            do {
                let found = try await Task.detached(priority: .utility) { try Self.read() }.value
                contents = found
                message = "Your Music library has no songs. Search Apple Music above."
                if app.catalog.store.appleMusic != true {
                    app.catalog.store.appleMusic = true
                    app.flash("\(found.tracks.count) \(found.tracks.count == 1 ? "song" : "songs") from Music", seconds: 3)
                }
            } catch {
                NSLog("Winamp couldn’t read the Music library: %@", String(describing: error))
                contents = Contents()
                message = "Allow Winamp under Media & Apple Music in Privacy settings, then click Reload"
            }
            isLoading = false
            app.catalog.forgetNames()
            app.refresh()
        }
    }

    // Music lists these built-in groups as playlists too.
    private static let categories: Set<ITLibDistinguishedPlaylistKind> = [
        .kindMusic, .kindMovies, .kindTVShows, .kindPodcasts, .kindAudiobooks, .kindRingtones,
        .kindVoiceMemos, .kindiTunesU, .kindApplications, .kindHomeVideos,
    ]
    private static func read() throws -> Contents {
        let library = try ITLibrary(apiVersion: "1.0")
        var contents = Contents()
        var playable: [NSNumber: Track] = [:]
        for item in library.allMediaItems where [.kindSong, .kindMusicVideo].contains(item.mediaKind) {
            let file = item.isDRMProtected ? nil : item.location.flatMap { $0.isFileURL ? URL(fileURLWithPath: $0.path) : nil }
            guard file != nil || item.mediaKind == .kindSong else { continue }
            let artist = item.artist?.name ?? ""
            var track = Track(
                file ?? AppleMusicSong.library(item), title: artist.isEmpty ? item.title : artist + " - " + item.title)
            track.duration = item.totalTime > 0 ? Double(item.totalTime) / 1000 : nil
            track.album = item.album.title
            track.video = item.isVideo ? true : nil

            var song = Song()
            song.tags[.title] = item.title
            song.tags[.artist] = artist
            song.tags[.album] = item.album.title ?? ""
            song.tags[.albumArtist] = item.album.albumArtist ?? ""
            song.tags[.genre] = item.genre
            song.tags[.year] = item.year > 0 ? String(item.year) : ""
            song.tags[.track] = item.trackNumber > 0 ? String(item.trackNumber) : ""
            song.tags[.disc] = item.album.discNumber > 0 ? String(item.album.discNumber) : ""
            song.duration = track.duration
            song.rating = item.isRatingComputed || item.rating < 20 ? nil : item.rating / 20
            song.added = item.addedDate?.timeIntervalSince1970

            playable[item.persistentID] = track
            contents.tracks.append(track)
            contents.songs[track.location] = song
        }
        for list in library.allPlaylists where !list.isPrimary && list.isVisible && list.kind != .folder {
            guard !Self.categories.contains(list.distinguishedKind) else { continue }
            let tracks = list.items.compactMap { playable[$0.persistentID] }
            guard !tracks.isEmpty else { continue }
            contents.lists.append(List(id: "music:\(list.persistentID)", name: list.name, tracks: tracks))
        }
        return contents
    }

    // Search results

    private(set) var results: [Track]?
    private(set) var searchMessage = ""
    private var found: [String: Song] = [:]
    private var covers: [String: URL] = [:]
    private var items: [String: MusicKit.Song] = [:]
    private var isSubscribed = false
    private var page: MusicItemCollection<MusicKit.Song>?
    var hasMore: Bool { page?.hasNextBatch == true }

    func cover(_ track: Track) -> URL? { covers[track.location] }
    func clearResults() {
        results = nil
        page = nil
    }
    func beginSearch() {
        results = []
        page = nil
        searchMessage = "Searching Apple Music…"
    }
    func endSearch(_ message: String) { searchMessage = message }
    // Apple sometimes answers with an empty body, which MusicKit reports as unreadable data.
    private func retrying<Reply>(_ request: () async throws -> Reply) async throws -> Reply {
        for pause in [300, 900] {
            do { return try await request() } catch is DecodingError {
                try await Task.sleep(for: .milliseconds(pause))
            }
        }
        do { return try await request() } catch is DecodingError {
            throw Failure("Apple Music didn’t answer. Try again in a moment.")
        }
    }
    @MainActor func search(_ text: String) async throws {
        try await authorize()
        var request = MusicCatalogSearchRequest(term: text, types: [MusicKit.Song.self])
        request.limit = 25
        let songs = try await retrying { try await request.response().songs }
        try Task.checkCancellation()
        show(songs)
        if !isSubscribed { Task { isSubscribed = (try? await MusicSubscription.current.canPlayCatalogContent) == true } }
    }
    @MainActor func loadMore() async throws {
        let next = try await retrying { try await page?.nextBatch() }
        try Task.checkCancellation()
        page = nil
        if let next { show(next) }
    }
    private func show(_ songs: MusicItemCollection<MusicKit.Song>) {
        page = songs
        var seen = Set((results ?? []).map(\.url))
        results? += songs.compactMap(track).filter { seen.insert($0.url).inserted }
    }
    private func track(_ item: MusicKit.Song) -> Track? {
        guard let url = item.url, case .catalog(let id) = AppleMusicSong(url) else { return nil }
        var track = Track(url, title: item.artistName + " - " + item.title)
        track.duration = item.duration
        track.album = item.albumTitle
        var song = Song()
        song.tags[.title] = item.title
        song.tags[.artist] = item.artistName
        song.tags[.album] = item.albumTitle ?? ""
        song.tags[.genre] = item.genreNames.first ?? ""
        song.tags[.year] = item.releaseDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
        song.tags[.track] = item.trackNumber.map(String.init) ?? ""
        song.tags[.disc] = item.discNumber.map(String.init) ?? ""
        song.duration = item.duration
        found[track.location] = song
        items[id] = item
        covers[track.location] = item.artwork?.url(width: 600, height: 600)
        return track
    }

    // Playback. The songs are protected, so only the system's own player can play them, at the Mac's volume.

    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
    private lazy var player = ApplicationMusicPlayer.shared
    private(set) var isStreaming = false
    private(set) var isReady = false
    private var pausedAt = Date.distantPast
    var position: Double { player.playbackTime }
    var isPlaying: Bool { player.state.playbackStatus == .playing }

    private func authorize() async throws {
        guard await MusicAuthorization.request() == .authorized else {
            throw Failure("Allow Winamp under Media & Apple Music in Privacy settings.")
        }
    }
    func begin() {
        isStreaming = true
        isReady = false
    }
    @MainActor func prepare(_ track: Track, _ song: AppleMusicSong, at position: Double) async throws -> Double? {
        try await authorize()
        let item: MusicKit.Song?
        switch song {
        case .catalog(let id):
            if !isSubscribed {
                isSubscribed = try await retrying { try await MusicSubscription.current.canPlayCatalogContent }
            }
            guard isSubscribed else {
                throw Failure("This song needs an Apple Music subscription. Sign in to Apple Music in the Music app.")
            }
            if items[id] == nil {
                let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: MusicItemID(id))
                items[id] = try await retrying { try await request.response().items.first }
            }
            item = items[id]
            if covers[track.location] == nil, let cover = item?.artwork?.url(width: 600, height: 600) {
                covers[track.location] = cover
                app.catalog.forgetArt(track)
            }
        case .library(let id): item = try await owned(id, named: app.catalog.tags(track)[.title])
        }
        try Task.checkCancellation()
        guard let item else { throw Failure("Apple Music no longer has this song.") }
        player.queue = [item]
        player.state.repeatMode = MusicPlayer.RepeatMode.none
        try await player.prepareToPlay()
        try Task.checkCancellation()
        if position > 0 { player.playbackTime = position }
        isReady = true
        return item.duration
    }
    // The Music library and MusicKit number songs differently. Only the play parameters hold both numbers.
    private func owned(_ id: String, named title: String) async throws -> MusicKit.Song? {
        struct Parameters: Decodable { let musicKit_persistentID: String? }
        var request = MusicLibraryRequest<MusicKit.Song>()
        request.filter(matching: \.title, equalTo: title)
        return try await request.response().items.first {
            guard let data = try? JSONEncoder().encode($0.playParameters) else { return false }
            return (try? JSONDecoder().decode(Parameters.self, from: data))?.musicKit_persistentID == id
        }
    }
    // The player needs a moment to obey. After that, sound means something else resumed it.
    var isResumed: Bool { isPlaying && -pausedAt.timeIntervalSinceNow > 1 }
    func play() async throws { try await player.play() }
    func pause() {
        guard isReady else { return }
        pausedAt = Date()
        player.pause()
    }
    func seek(_ time: Double) { if isReady { player.playbackTime = time } }
    // Stopping can't cancel a start that is still on its way.
    func silence() { if !isReady { player.stop() } }
    func stop() {
        if isReady { player.stop() }
        isStreaming = false
        isReady = false
    }
}
