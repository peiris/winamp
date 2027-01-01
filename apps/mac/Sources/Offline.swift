import AVFoundation
import CryptoKit

final class OfflineLibrary {
    private struct Refused: Error {}
    private var saving = Set<URL>()
    private let session = URLSession(configuration: .ephemeral)
    var folder: URL {
        app.settingsURL.deletingLastPathComponent().appendingPathComponent("Offline", isDirectory: true)
    }

    private func location(_ track: Track) -> URL {
        let video = track.youtube?.video
        let key = video.map { "youtube:" + $0 } ?? track.url.absoluteString
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        let kind = track.url.pathExtension.lowercased()
        let type = video != nil ? "m4a" : Playlist.audio.contains(kind) ? kind : "mp3"
        return folder.appendingPathComponent(name + "." + type)
    }

    func file(for track: Track) -> URL? {
        if track.url.isFileURL { return track.url }
        guard !app.testing else { return nil }
        return copy(of: track) ?? saved.first { isSameSong($0, track) }.flatMap(copy)
    }

    private var saved: [Track] { app.prefs.library.filter { !$0.url.isFileURL } }

    private func copy(of track: Track) -> URL? {
        let file = location(track)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    // YouTube often has several uploads of one song, a few seconds apart in length.
    private func isSameSong(_ a: Track, _ b: Track) -> Bool {
        guard a.youtube?.video != nil, b.youtube?.video != nil, let first = a.duration, let second = b.duration,
            abs(first - second) <= 15
        else { return false }
        return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedSame
    }

    func save(_ track: Track, from source: URL) {
        guard !app.testing, file(for: track) == nil else { return }
        let file = location(track)
        guard saving.insert(file).inserted else { return }
        Task { @MainActor in
            defer { saving.remove(file) }
            guard await fetch(track, from: source, to: file) else { return }
            list(track)
            app.catalog.noteAdditions()
            app.catalog.scan()
            app.refresh()
        }
    }

    private func fetch(_ track: Track, from source: URL, to file: URL) async -> Bool {
        var source = source
        for attempt in 1...3 {
            do {
                try await download(source, to: file)
                return true
            } catch {
                guard attempt < 3, error is Refused, let video = track.youtube?.video,
                    let fresh = try? await app.music.freshSource(video).audio
                else { return false }
                source = fresh
            }
        }
        return false
    }

    private func list(_ track: Track) {
        let file = location(track)
        if saved.contains(where: { location($0) == file }) { return }
        if saved.contains(where: { isSameSong($0, track) }) {
            remove(track)
        } else {
            app.prefs.library.append(track)
        }
    }

    func restore() {
        guard !app.testing else { return }
        let library = app.prefs.library
        app.prefs.library = []
        for track in library {
            if track.url.isFileURL {
                app.prefs.library.append(track)
            } else if copy(of: track) != nil {
                list(track)
            }
        }
        for track in app.prefs.recent.reversed() + app.prefs.queue.tracks + app.prefs.bookmarks
        where !track.url.isFileURL && copy(of: track) != nil { list(track) }
    }

    func remove(_ track: Track) {
        guard !app.testing, !track.url.isFileURL else { return }
        try? FileManager.default.removeItem(at: location(track))
    }

    private nonisolated func download(_ source: URL, to file: URL) async throws {
        let files = FileManager.default
        let part = files.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension(file.pathExtension)
        defer { try? files.removeItem(at: part) }
        guard files.createFile(atPath: part.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        var offset = 0
        var total = Int.max
        if source.isFileURL {
            try handle.write(contentsOf: Data(contentsOf: source, options: .mappedIfSafe))
            total = 0
        }
        while offset < total {
            let response = try await chunk(source, from: offset, to: handle)
            let end = Int(try handle.offset())
            guard end > offset else { throw URLError(.zeroByteResource) }
            offset = end
            let range = response.value(forHTTPHeaderField: "Content-Range")
            total =
                response.statusCode == 206
                ? range?.split(separator: "/").last.flatMap { Int($0) } ?? offset : offset
        }
        _ = try AVAudioFile(forReading: part)
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.moveItem(at: part, to: file)
    }

    // YouTube slows whole-file requests to playback speed. Ranges of 10 MB arrive at full speed.
    private nonisolated func chunk(_ source: URL, from offset: Int, to file: FileHandle) async throws -> HTTPURLResponse {
        var request = URLRequest(url: source, timeoutInterval: 30)
        request.setValue(YouTubeMusic.agent, forHTTPHeaderField: "User-Agent")
        request.setValue("bytes=\(offset)-\(offset + 9_999_999)", forHTTPHeaderField: "Range")
        var attempt = 1
        while true {
            do {
                try file.truncate(atOffset: UInt64(offset))
                let (_, response) = try await Download.run(
                    request, in: session, limit: 2_000_000_000 - offset, to: file)
                if response.statusCode == 403 { throw Refused() }
                guard response.statusCode == 206 || (response.statusCode == 200 && offset == 0) else {
                    throw URLError(.badServerResponse)
                }
                return response
            } catch {
                if attempt == 3 || error is Refused { throw error }
                try await Task.sleep(for: .seconds(2 * attempt))
                attempt += 1
            }
        }
    }
}
