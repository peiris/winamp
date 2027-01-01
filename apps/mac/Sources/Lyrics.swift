import AVFoundation
import CryptoKit
import Foundation

// Timed lyrics from LRCLIB and NetEase Cloud Music, matched to the singing and kept on disk.
final class Lyrics {
    private struct Match: Decodable {
        var trackName: String?
        var artistName: String?
        var duration: Double?
        var syncedLyrics: String?
    }
    private var song = ""
    private var sheet: LyricSheet?
    private var search: Task<Void, Never>?
    private var listener: Process?
    private var nextCheck = Date.distantPast
    private var nextSave = Date.distantPast
    private var patience = Date.distantPast
    private(set) var lines: [LyricLine] = [] { didSet { edition += 1 } }
    private(set) var edition = 0

    private var playing: Track? { app.playingTrack ?? app.current }

    var showing: Bool {
        app.prefs.lyrics == true && (app.status == .playing || app.status == .paused) && !lines.isEmpty
            && playing?.location == song
    }

    var isOn: Bool { app.prefs.lyrics == true }
    var shift: Double { sheet?.shift ?? 0 }
    var time: Double { (app.deck?.heard ?? app.elapsed) + shift }
    // The line being sung, counted from it. Lines appear a moment before they are sung.
    func line(_ step: Int = 0) -> String {
        guard showing else { return "" }
        let now = lines.lastIndex { $0.start - 0.15 <= time } ?? -1
        return lines.indices.contains(now + step) ? lines[now + step].text : ""
    }
    // Stands in for real lyrics in skin previews and checks.
    func rehearse() {
        app.prefs.lyrics = true
        song = playing?.location ?? ""
        sheet = LyricSheet(versions: [""])
        lines = ["Turning slowly in the dark", "Every window holds a light", "Round and round we drift away", "Until the morning comes"]
            .enumerated().map { i, text in
                let start = Double(i) * 5 + app.elapsed - 6
                return LyricLine(text: text, marks: [.init(place: 0, time: start), .init(place: text.count, time: start + 3)])
            }
    }
    func move(to seconds: Double) {
        guard isOn, showing, var sheet, let track = playing, seconds.isFinite else {
            app.flash(isOn ? "No lyrics for this song" : "Lyrics are off")
            return
        }
        let shift = (min(30, max(-30, seconds)) * 100).rounded() / 100
        sheet.shift = shift == 0 ? nil : shift
        self.sheet = sheet
        if !app.testing { sheet.save(to: file(for: track)) }
        edition += 1
        let size = String(format: "%g s", abs(shift))
        app.flash(shift == 0 ? "Lyrics on their own time" : "Lyrics \(size) \(shift > 0 ? "earlier" : "later")")
    }

    func toggle() {
        app.prefs.lyrics = app.prefs.lyrics != true
        search?.cancel()
        search = nil
        song = ""
        sheet = nil
        lines = []
        update()
        if app.prefs.lyrics != true {
            app.flash("Lyrics off", seconds: 0.8)
        } else if app.status != .playing && app.status != .paused {
            app.flash("Lyrics on")
        } else if song.isEmpty {
            app.flash("No lyrics for this song", seconds: 2.5)
        } else if lines.isEmpty {
            app.flash("Finding lyrics...", seconds: 40)
        } else {
            app.messageUntil = .distantPast
        }
    }

    func update() {
        guard app.prefs.lyrics == true, !app.testing, app.status == .playing || app.status == .paused,
            let track = playing, app.duration > 0
        else { return }
        guard track.location != song else {
            matchToSinging(track)
            return
        }
        search?.cancel()
        search = nil
        song = track.location
        sheet = nil
        lines = []
        nextCheck = .distantPast
        nextSave = .distantPast
        if let saved = LyricSheet(file(for: track)) {
            hold(saved)
            return
        }
        let tags = app.catalog.tags(track), length = app.duration
        search = Task { @MainActor [weak self] in
            do {
                // NetEase timed these lyrics to this very recording, so they need no matching.
                if let song = track.netease, let text = try? await app.netease.lyrics(of: song), !LyricTiming.parse(text).isEmpty {
                    guard let self, !Task.isCancelled else { return }
                    self.search = nil
                    var sheet = LyricSheet(versions: [text])
                    sheet.checked = true
                    sheet.save(to: self.file(for: track))
                    self.hold(sheet)
                    return
                }
                let versions = try await Self.find(tags[.artist], tags[.title], length: length)
                guard let self, !Task.isCancelled else { return }
                self.search = nil
                guard !versions.isEmpty else {
                    app.flash("No lyrics for this song", seconds: 2.5)
                    return
                }
                let sheet = LyricSheet(versions: versions)
                sheet.save(to: self.file(for: track))
                self.hold(sheet)
            } catch {
                guard !Task.isCancelled else { return }
                app.flash("Could not get lyrics", seconds: 2.5)
            }
        }
    }

    // Lyrics wait to be matched, because their own times are often wrong.
    private func hold(_ sheet: LyricSheet) {
        self.sheet = sheet
        patience = Date().addingTimeInterval(30)
        if #available(macOS 26, *), !sheet.checked { return }
        show(sheet)
    }
    private func show(_ sheet: LyricSheet) {
        lines = sheet.timed ?? LyricTiming.parse(sheet.versions[0])
        if app.message == "Finding lyrics..." { app.messageUntil = .distantPast }
    }

    // Needs the whole song, which arrives a few seconds after a YouTube song starts.
    private func matchToSinging(_ track: Track) {
        guard #available(macOS 26, *), let sheet, !sheet.checked, nextCheck < Date() else { return }
        nextCheck = Date().addingTimeInterval(0.5)
        if lines.isEmpty, patience < Date() { show(sheet) }
        guard listener == nil else { return }
        if app.offline.file(for: track) == nil, app.source?.canSave != false, let source = app.source?.audio, nextSave < Date() {
            nextSave = Date().addingTimeInterval(10)
            app.offline.save(track, from: source)
        }
        guard let audio = app.offline.file(for: track),
            let sound = try? AVAudioFile(forReading: audio),
            abs(Double(sound.length) / sound.processingFormat.sampleRate - app.duration) < 1.5
        else { return }
        // Inside the player the recognizer takes over a minute for a song. On its own it takes a few seconds.
        let process = Process()
        let file = file(for: track), location = track.location
        process.executableURL = Bundle.main.executableURL
        process.arguments = [LyricSheet.flag, audio.path, file.path]
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.listener = nil
                guard self.song == location else { return }
                if var result = LyricSheet(file), result.checked {
                    result.shift = self.sheet?.shift
                    if result.shift != nil { result.save(to: file) }
                    self.sheet = result
                    self.show(result)
                } else {
                    self.nextCheck = Date().addingTimeInterval(60)
                    self.show(sheet)
                }
            }
        }
        do {
            try process.run()
            listener = process
        } catch {
            nextCheck = .distantFuture
            show(sheet)
        }
    }

    private func file(for track: Track) -> URL {
        let name = SHA256.hash(data: Data(track.location.utf8)).map { String(format: "%02x", $0) }.joined()
        return app.settingsURL.deletingLastPathComponent().appendingPathComponent("Lyrics/" + name + ".json")
    }

    // NetEase knows many songs that LRCLIB doesn't, above all Chinese ones.
    private static func find(_ artist: String, _ title: String, length: Double) async throws -> [String] {
        var versions: [String] = []
        var problem: Error?
        do { versions = try await searchLRCLIB(artist, title, length: length) } catch { problem = error }
        if !versions.isEmpty { return versions }
        if !artist.isEmpty, !title.isEmpty, let text = try? await searchNetEase(artist, title, length: length) { return [text] }
        if let problem { throw problem }
        return []
    }
    private static func searchNetEase(_ artist: String, _ title: String, length: Double) async throws -> String? {
        let name = words(plain(title)), singer = words(artist)
        let songs = try await app.netease.matches(plain(artist) + " " + plain(title)).filter {
            let tags = app.catalog.tags($0)
            let lead = tags[.artist].components(separatedBy: CharacterSet(charactersIn: ",&;")).first ?? ""
            return words(plain(tags[.title])) == name && !lead.isEmpty && singer.contains(words(lead))
                && abs(($0.duration ?? 0) - length) <= 3
        }.sorted { abs($0.duration! - length) < abs($1.duration! - length) }
        for case let song? in songs.prefix(3).map(\.netease) {
            let text = try await app.netease.lyrics(of: song)
            if !LyricTiming.parse(text).isEmpty { return text }
        }
        return nil
    }
    private static func searchLRCLIB(_ artist: String, _ title: String, length: Double) async throws -> [String] {
        let short = plain(title)
        let whole = words(artist + " " + title)
        var queries = [["artist_name": artist, "track_name": title]]
        if short != title { queries.append(["artist_name": artist, "track_name": short]) }
        queries.append(["q": plain(artist) + " " + short])
        for query in queries where !query.values.contains("") {
            var address = URLComponents(string: "https://lrclib.net/api/search")!
            address.queryItems = query.map { URLQueryItem(name: $0, value: $1) }
            let request = URLRequest(url: address.url!, timeoutInterval: 20)
            let (data, response) = try await Download.run(request, limit: 5_000_000)
            guard response.statusCode == 200 else { throw URLError(.badServerResponse) }
            // Another recording of the same song has other timings, so the length must agree.
            let found = try JSONDecoder().decode([Match].self, from: data).filter {
                guard let name = $0.trackName, let singer = $0.artistName, let time = $0.duration,
                    let text = $0.syncedLyrics, !text.isEmpty, text.utf8.count < 100_000,
                    name.utf8.count < 1000, singer.utf8.count < 1000, abs(time - length) <= 3
                else { return false }
                let lead = singer.components(separatedBy: CharacterSet(charactersIn: ",&;")).first ?? singer
                return whole.contains(words(plain(name))) && whole.contains(words(plain(lead)))
            }.sorted { abs($0.duration! - length) < abs($1.duration! - length) }
            var versions: [String] = []
            for case let text? in found.map(\.syncedLyrics)
            where !versions.contains(text) && !LyricTiming.parse(text).isEmpty { versions.append(text) }
            if !versions.isEmpty { return Array(versions.prefix(20)) }
        }
        return []
    }
    private static func plain(_ title: String) -> String {
        let bare = title.replacing(/[(\[][^)\]]*[)\]]/, with: "").replacing(/(?i)\s(feat|ft)\.?\s.*$/, with: "")
            .trimmingCharacters(in: .whitespaces)
        return bare.isEmpty ? title : bare
    }
    private static func words(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .replacing(/['’]/, with: "")
        return " " + folded.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
    }
}
