import Foundation
import iTunesLibrary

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
        var locked = 0
    }

    private var contents = Contents()
    private(set) var message = ""
    private var isLoading = false
    private var isOpen = false

    var lists: [List] { contents.lists }
    func owns(_ section: String) -> Bool { section == Self.section || section.hasPrefix("music:") }
    func tracks(in section: String) -> [Track] {
        section == Self.section ? contents.tracks : contents.lists.first { $0.id == section }?.tracks ?? []
    }
    func song(_ track: Track) -> Song? { contents.songs[track.location] }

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
                message =
                    found.locked > 0
                    ? "Songs that only stream from Apple Music can’t play here" : "Your Music library has no songs"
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
            guard !item.isDRMProtected, let location = item.location, location.isFileURL else {
                contents.locked += 1
                continue
            }
            let artist = item.artist?.name ?? ""
            var track = Track(
                URL(fileURLWithPath: location.path), title: artist.isEmpty ? item.title : artist + " - " + item.title)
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
}
