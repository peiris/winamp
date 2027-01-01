import Foundation
import UniformTypeIdentifiers

struct YouTube: Equatable {
    let video: String?
    let list: String?
    let start: Int
    static func owns(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return ["youtube.com", "youtu.be", "youtube-nocookie.com"].contains {
            host == $0 || host.hasSuffix("." + $0)
        }
    }
    init?(_ url: URL) {
        guard Self.owns(url), ["https", "http"].contains(url.scheme?.lowercased()) else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func field(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let path = url.pathComponents.dropFirst()
        var id = field("v")
        if url.host?.hasSuffix("youtu.be") == true {
            id = path.first
        } else if ["live", "embed", "shorts", "v"].contains(path.first) {
            id = path.dropFirst().first
        }
        func valid(_ s: String?, _ pattern: String) -> String? {
            guard let s, s.range(of: pattern, options: .regularExpression) != nil else { return nil }
            return s
        }
        video = valid(id, "^[a-zA-Z0-9_-]{11}$")
        list = valid(field("list"), "^[a-zA-Z0-9_-]{2,128}$")
        guard video != nil || list != nil else { return nil }
        let time = field("t") ?? field("start") ?? ""
        var seconds = 0
        for match in time.matches(of: /([0-9]{1,7})([hms]?)/) {
            seconds += (Int(match.1) ?? 0) * (match.2 == "h" ? 3600 : match.2 == "m" ? 60 : 1)
        }
        start = min(seconds, 86400)
    }
}

// A song, playlist or album on NetEase Cloud Music. The site writes its own addresses after a #.
struct NetEase: Equatable {
    enum Kind: String { case song, playlist, album }
    let kind: Kind
    let id: Int
    var url: URL { URL(string: "https://music.163.com/\(kind.rawValue)?id=\(id)")! }

    static func owns(_ url: URL) -> Bool {
        ["music.163.com", "y.music.163.com"].contains(url.host?.lowercased())
    }
    init(_ kind: Kind, _ id: Int) {
        self.kind = kind
        self.id = id
    }
    init?(_ url: URL) {
        guard Self.owns(url), ["https", "http"].contains(url.scheme?.lowercased()) else { return nil }
        let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?.fragment.flatMap {
            $0.hasPrefix("/") ? URLComponents(string: $0) : nil
        }
        guard let address = page ?? URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let path = address.path.split(separator: "/").map(String.init)
        let kinds = ["song": Kind.song, "playlist": .playlist, "toplist": .playlist, "album": .album]
        guard let place = path.firstIndex(where: { kinds[$0] != nil }), let kind = kinds[path[place]],
            // A direct link to the sound ends in .mp3.
            let text = address.queryItems?.first(where: { $0.name == "id" })?.value ?? path.dropFirst(place + 1).first,
            let id = Int(text.prefix { $0.isASCII && $0.isNumber }), id > 0
        else { return nil }
        self.init(kind, id)
    }
}

struct Track: Codable, Equatable {
    var url: URL
    var title: String
    var duration: Double?
    var album: String?
    var video: Bool?
    var youtube: YouTube? { YouTube(url) }
    var netease: NetEase? { NetEase(url) }
    var location: String {
        guard url.isFileURL else { return url.absoluteString }
        return url.fragment.map { url.path + "#" + $0 } ?? url.path
    }
    init(_ url: URL, title: String? = nil) {
        self.url = url
        let yt = YouTube(url)
        self.title =
            title
            ?? (yt.map { "YouTube • " + ($0.video ?? $0.list ?? "") }
                ?? NetEase(url).map { "NetEase • \($0.id)" }
                ?? (url.isFileURL
                    ? url.deletingPathExtension().lastPathComponent : url.host ?? url.absoluteString))
    }
    static func link(_ value: String) -> Track? {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        for domain in [
            "youtube.com/", "youtu.be/", "music.youtube.com/", "www.youtube.com/", "m.youtube.com/",
            "music.163.com/", "y.music.163.com/",
        ] where text.lowercased().hasPrefix(domain) { text = "https://" + text }
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()),
            url.host != nil,
            !YouTube.owns(url) || YouTube(url) != nil
        else { return nil }
        if NetEase.owns(url) { return NetEase(url).map { Track($0.url) } }
        return Track(url)
    }
}

struct Queue: Codable {
    var tracks: [Track] = []
    var index = 0
    var shuffle = false
    var loop = 0
    var bag: [Int] = []
    var history: [Int] = []
    var current: Track? { tracks.indices.contains(index) ? tracks[index] : nil }
    mutating func resetShuffle() {
        bag = tracks.indices.filter { $0 != index }.shuffled()
        history = []
    }
    mutating func select(_ i: Int) {
        index = tracks.indices.contains(i) ? i : 0
        resetShuffle()
    }
    mutating func advance(_ delta: Int, automatic: Bool = false) -> Bool {
        guard !tracks.isEmpty else { return false }
        if automatic && loop == 2 { return true }
        if shuffle {
            if delta < 0 {
                guard let last = history.popLast() else { return true }
                bag.append(index)
                index = last
            } else {
                if bag.isEmpty {
                    if automatic && loop == 0 { return false }
                    resetShuffle()
                }
                history.append(index)
                index = bag.popLast() ?? index
            }
        } else {
            if automatic && index == tracks.count - 1 && loop == 0 { return false }
            index = (index + delta + tracks.count) % tracks.count
        }
        return true
    }
}

struct Settings: Codable {
    var queue = Queue()
    var bookmarks: [Track] = []
    var library: [Track] = []
    var recent: [Track] = []
    var resume: Double?
    var counts: [String: Int] = [:]
    var volume = 55
    var muted = false
    var remaining = false
    var onTop = false
    var showLibrary = true
    var showPlaylist = false
    var showEQ = false
    static let defaultScale = 1.0
    static let scalePercentages = [100, 125, 150, 200]
    static let scales = scalePercentages.map { Double($0) / 100 }
    var scale: Double = Self.defaultScale
    private var scaleDefaultsVersion: Int? = 4

    mutating func migratePlayerScale() {
        let version = scaleDefaultsVersion ?? 0
        guard version < 4 else { return }
        // Version 3 drew 100% at 1.25. Keep the percentage that was chosen.
        if version == 3 { scale /= 1.25 }
        scale = Self.scales.min { abs($0 - scale) < abs($1 - scale) } ?? Self.defaultScale
        scaleDefaultsVersion = 4
    }

    mutating func migrateMainWindowTitle() {
        for old in ["winamp", "winamp-mac", "WinAmp-mac"] {
            guard let frame = frames.removeValue(forKey: old) else { continue }
            if frames["Winamp"] == nil { frames["Winamp"] = frame }
        }
    }

    var theme = 0
    var skinSizes: [String: String]?
    var skinSounds: Bool?
    var evenVolume: Bool?
    var outputDevice: String?
    var enabledPlugins: [String]?
    var pluginData: [String: [String: String]]?
    var visualEngine: String?
    var visualPreset: String?
    var fadeStart: Bool?
    var fadePause: Bool?
    var fadeSeek: Bool?
    var fadeEnd: Bool?
    var fadeLength: Int?
    var trimSilence: Bool?
    var manualAdvance: Bool?
    var quietSongs: Bool?
    var milkdrop: Bool?
    var closedVideo: Bool?
    var lyrics: Bool?
    var scene: Int?
    var classic: String?
    var analyzerColors: String?
    var scopeStyle: String?
    var thinBands: Bool?
    var hidePeaks: Bool?
    var barFall: Int?
    var peakFall: Int?
    static let barFalls: [Float] = [0.25, 0.5, 1, 1.4, 2.7]
    static let peakFalls: [Float] = [0.25, 0.5, 1, 2, 3.2]
    var skin: String?
    var eq = false
    var autoEQ = false
    var gains = Array(repeating: 0.0, count: 11)
    var presets: [String: [Double]] = [:]
    var byTrack: [String: [Double]] = [:]
    var balance: Double = 0
    var crossfade = false
    var fadeSeconds = 3
    var visual = 0
    var scrollTitle = true
    var globalKeys = true
    var windowScale: Double?
    var frames: [String: String] = [:]
}

enum Playlist {
    static let sound = [
        "mp3", "mp2", "mp1", "m4a", "aac", "alac", "flac", "wav", "aif", "aiff", "aifc", "caf", "au", "snd", "ogg",
        "oga", "opus", "wma", "ape", "wv", "tta", "ac3", "dts", "mka", "amr", "dsf", "dff",
    ]
    static let modules = [
        "mod", "xm", "s3m", "it", "mptm", "mtm", "669", "stm", "ult", "med", "okt", "far", "amf", "dmf", "psm", "umx",
    ]
    static let games = ["nsf", "nsfe", "spc", "gbs", "vgm", "vgz", "gym", "hes", "kss", "ay", "sap"]
    static let midi = ["mid", "midi", "rmi", "kar"]
    static let movies = [
        "nsv", "mp4", "m4v", "mov", "mkv", "webm", "avi", "wmv", "asf", "flv", "mpg", "mpeg", "vob", "ts", "m2ts",
        "mts", "3gp", "ogv",
    ]
    static let audio = sound + modules + games + midi + movies
    static let lists = ["m3u", "m3u8", "pls", "xspf", "cue"]
    // One game file can hold a whole soundtrack. The player fills this in, because reading them needs the decoders.
    static var songs: (URL) -> [Track] = { [Track($0)] }

    static func parse(_ content: String, relativeTo file: URL) -> [Track] {
        switch file.pathExtension.lowercased() {
        case "cue": return file.isFileURL ? CueSheet.read(content, at: file).tracks : []
        case "xspf": return SharedPlaylist.read(content, at: file)
        default: break
        }
        var title: String?
        var length: Double?
        var result: [Track] = []
        let lines = content.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        if lines.contains(where: { $0.hasPrefix("#EXT-X-") }) { return [Track(file)] }
        var names = [String: String]()
        var lengths = [String: Double]()
        for row in lines where row.lowercased().hasPrefix("length") {
            let pair = row.dropFirst(6).split(separator: "=", maxSplits: 1)
            if pair.count == 2 { lengths[String(pair[0])] = Double(pair[1]) }
        }
        for row in lines where row.lowercased().hasPrefix("title") {
            let pair = row.dropFirst(5).split(separator: "=", maxSplits: 1)
            if pair.count == 2 { names[String(pair[0])] = String(pair[1]) }
        }
        for var line in lines where !line.isEmpty {
            if result.count == 100_000 { break }
            if line.hasPrefix("#EXTINF:") {
                let fields = line.dropFirst(8).split(
                    separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
                length = fields.first.flatMap { Double($0) }
                title = fields.dropFirst().first.map(String.init)
                continue
            }
            if line.hasPrefix("#"), !isFile(line, beside: file) { continue }
            if file.pathExtension.lowercased() == "pls" {
                let pair = line.split(separator: "=", maxSplits: 1)
                guard pair.count == 2, pair[0].lowercased().hasPrefix("file") else { continue }
                title = names[String(pair[0].dropFirst(4))]
                length = lengths[String(pair[0].dropFirst(4))]
                line = String(pair[1])
            }
            let start = result.count
            defer {
                if result.count > start, let length, length > 0, length < 1e8 {
                    result[start].duration = length
                }
                title = nil
                length = nil
            }
            if let url = resolve(line, in: file) { result.append(Track(url, title: title)) }
        }
        return result
    }
    static func resolve(_ line: String, in list: URL) -> URL? {
        if let link = Track.link(line) { return link.url }
        guard list.isFileURL else {
            return URL(string: line, relativeTo: list).flatMap { Track.link($0.absoluteURL.absoluteString)?.url }
        }
        let folder = list.deletingLastPathComponent()
        var line = line
        if line.contains("\\"), !isFile(line, beside: list) {
            line = line.replacingOccurrences(of: "\\", with: "/")
            if line.dropFirst().first == ":", line.first?.isLetter == true { line.removeFirst(2) }
        }
        if line.hasPrefix("file://") { return URL(string: line).flatMap { $0.isFileURL && isMedia($0) ? $0 : nil } }
        var url = URL(fileURLWithPath: line, relativeTo: folder).standardizedFileURL
        // Winamp wrote \Music\Song.mp3 for a file on the playlist's own drive.
        if line.hasPrefix("/"), !FileManager.default.fileExists(atPath: url.path),
            let volume = try? list.resourceValues(forKeys: [.volumeURLKey]).volume, volume.path != "/"
        {
            let moved = volume.appendingPathComponent(line).standardizedFileURL
            if FileManager.default.fileExists(atPath: moved.path) { url = moved }
        }
        return isMedia(url) ? url : nil
    }
    private static func isFile(_ line: String, beside list: URL) -> Bool {
        list.isFileURL
            && FileManager.default.fileExists(
                atPath: URL(fileURLWithPath: line, relativeTo: list.deletingLastPathComponent()).path)
    }
    static func read(_ url: URL) -> [Track] {
        if !url.isFileURL { return Track.link(url.absoluteString).map { [$0] } ?? [] }
        if url.hasDirectoryPath,
            let items = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles, .skipsPackageDescendants])
        {
            var files = [URL]()
            var sheets = [(URL, [Track])]()
            var covered = Set<String>()
            for case let item as URL in items {
                let ext = item.pathExtension.lowercased()
                if ext == "cue", let content = content(of: item) {
                    let sheet = CueSheet.read(content, at: item)
                    if !sheet.tracks.isEmpty {
                        sheets.append((item, sheet.tracks))
                        covered.formUnion(sheet.files)
                    }
                } else if audio.contains(ext), !isSourceCode(item) {
                    files.append(item)
                }
            }
            let single = files.filter { !covered.contains($0.standardizedFileURL.path) }.map { ($0, songs($0)) }
            return (single + sheets).sorted { $0.0.path.localizedStandardCompare($1.0.path) == .orderedAscending }
                .flatMap(\.1)
        }
        if lists.contains(url.pathExtension.lowercased()) {
            return content(of: url).map { parse($0, relativeTo: url) } ?? []
        }
        return isMedia(url) ? url.fragment == nil ? songs(url) : [Track(url)] : []
    }
    private static func content(of list: URL) -> String? {
        guard list.isRegularFile, let size = try? list.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size < 50_000_000, let data = try? Data(contentsOf: list)
        else { return nil }
        return text(data)
    }
    // TypeScript and Go use the names of video streams and tracker songs.
    private static func isSourceCode(_ url: URL) -> Bool {
        guard ["ts", "mts", "mod"].contains(url.pathExtension.lowercased()), let file = try? FileHandle(forReadingFrom: url)
        else { return false }
        defer { try? file.close() }
        return (try? file.read(upToCount: 1084))?.contains(0) != true
    }
    private static func isMedia(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if isSourceCode(url) { return false }
        return audio.contains(ext) || UTType(filenameExtension: ext)?.conforms(to: .audiovisualContent) == true
    }
    // Winamp saves .m3u and .pls files in the Windows ANSI code page.
    static func text(_ data: Data) -> String {
        let wide = data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff])
        let text =
            (wide ? String(data: data, encoding: .utf16) : nil) ?? String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
        return text.hasPrefix("\u{feff}") ? String(text.dropFirst()) : text
    }
    static func write(_ tracks: [Track]) -> String {
        "#EXTM3U\n"
            + tracks.map {
                "#EXTINF:\($0.duration.map(wholeSeconds) ?? -1),"
                    + $0.title.components(separatedBy: .newlines).joined(separator: " ") + "\n\($0.url.absoluteString)\n"
            }.joined()
    }
}
// Each track of a CUE sheet plays a part of one file, written as album.flac#t=12.5,190.25.
enum CueSheet {
    static func read(_ content: String, at sheet: URL) -> (tracks: [Track], files: Set<String>) {
        struct Entry {
            var file: URL
            var title = "", performer = ""
            var start: Double?
        }
        var entries = [Entry]()
        var file: URL?
        var album = "", performer = ""
        var inTrack = false
        for line in content.components(separatedBy: .newlines) {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            switch parts[0].uppercased() {
            case "FILE":
                file = find(name(value), beside: sheet)
                inTrack = false
            case "TRACK":
                inTrack = value.uppercased().hasSuffix("AUDIO") && entries.count < 1000
                if inTrack, let file { entries.append(Entry(file: file)) }
                inTrack = inTrack && file != nil
            case "TITLE":
                if inTrack { entries[entries.count - 1].title = unquoted(value) } else { album = unquoted(value) }
            case "PERFORMER":
                if inTrack { entries[entries.count - 1].performer = unquoted(value) } else { performer = unquoted(value) }
            case "INDEX":
                let index = value.split(separator: " ")
                if inTrack, index.count == 2, Int(index[0]) == 1 { entries[entries.count - 1].start = time(index[1]) }
            default: break
            }
        }
        entries.removeAll { $0.start == nil }
        let tracks = entries.indices.compactMap { i -> Track? in
            let entry = entries[i]
            let start = entry.start ?? 0
            let next = entries.indices.contains(i + 1) && entries[i + 1].file == entry.file ? entries[i + 1].start : nil
            let end = next.flatMap { $0 > start ? $0 : nil }
            let title = entry.title.isEmpty ? "Track \(i + 1)" : entry.title
            let artist = entry.performer.isEmpty ? performer : entry.performer
            guard let url = entry.file.part("t=" + number(start) + (end.map { "," + number($0) } ?? "")) else { return nil }
            var track = Track(url, title: artist.isEmpty ? title : artist + " - " + title)
            track.duration = end.map { $0 - start }
            track.album = album.isEmpty ? nil : album
            return track
        }
        return (tracks, Set(entries.map { $0.file.standardizedFileURL.path }))
    }
    private static func number(_ seconds: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), seconds)
    }
    // Minutes, seconds and frames of 1/75 second.
    private static func time(_ text: Substring) -> Double? {
        let parts = text.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 3, parts.allSatisfy({ $0.isFinite && $0 >= 0 && $0 < 100_000 }) else { return nil }
        return parts[0] * 60 + parts[1] + parts[2] / 75
    }
    private static func unquoted(_ value: String) -> String {
        guard value.hasPrefix("\"") else { return value }
        return String(value.dropFirst().prefix { $0 != "\"" })
    }
    private static func name(_ value: String) -> String {
        if value.hasPrefix("\"") { return unquoted(value) }
        return value.lastIndex(of: " ").map { String(value[..<$0]) } ?? value
    }
    // Sheets often name the .wav that was ripped while the .flac made from it sits beside them.
    private static func find(_ name: String, beside sheet: URL) -> URL? {
        guard let url = Playlist.resolve(name, in: sheet), url.isFileURL else { return nil }
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let stem = url.deletingPathExtension()
        return Playlist.sound.lazy.map { stem.appendingPathExtension($0) }.first {
            FileManager.default.fileExists(atPath: $0.path)
        }
    }
}

private final class SharedPlaylist: NSObject, XMLParserDelegate {
    private let file: URL
    private var tracks = [Track]()
    private var fields = [String: String]()
    private var text = ""
    private var inTrack = false
    private init(_ file: URL) { self.file = file }

    static func read(_ content: String, at file: URL) -> [Track] {
        let reader = SharedPlaylist(file)
        let parser = XMLParser(data: Data(content.utf8))
        parser.delegate = reader
        parser.parse()
        return reader.tracks
    }
    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        text = ""
        guard name == "track" else { return }
        inTrack = true
        fields = [:]
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if text.utf8.count < 20_000 { text += string } }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard inTrack else { return }
        guard name == "track" else {
            if fields[name] == nil { fields[name] = text.trimmingCharacters(in: .whitespacesAndNewlines) }
            return
        }
        inTrack = false
        guard let location = fields["location"], !location.isEmpty else { return }
        let plain = location.contains("://") ? location : location.removingPercentEncoding ?? location
        guard let url = Playlist.resolve(plain, in: file) else { return }
        let title = [fields["creator"], fields["title"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " - ")
        var track = Track(url, title: title.isEmpty ? nil : title)
        track.duration = fields["duration"].flatMap { Double($0) }.flatMap { $0 > 0 && $0 < 1e11 ? $0 / 1000 : nil }
        track.album = fields["album"].flatMap { $0.isEmpty ? nil : $0 }
        tracks.append(track)
        if tracks.count == 100_000 { parser.abortParsing() }
    }
}

func wholeSeconds(_ seconds: Double) -> Int { seconds.isFinite ? Int(max(0, min(seconds, 1e8))) : 0 }

func clockText(_ seconds: Double) -> String {
    let t = wholeSeconds(seconds)
    return String(format: "%02d:%02d", t / 60, t % 60)
}

func trackTime(_ seconds: Double) -> String {
    let time = wholeSeconds(seconds)
    if time >= 3600 { return String(format: "%d:%02d:%02d", time / 3600, time / 60 % 60, time % 60) }
    return String(format: "%d:%02d", time / 60, time % 60)
}

extension URL {
    // The file itself, for a track that is only a part of it.
    var whole: URL { isFileURL && fragment != nil ? URL(fileURLWithPath: path) : self }
    func part(_ name: String) -> URL? {
        var parts = URLComponents(url: self, resolvingAgainstBaseURL: true)
        parts?.fragment = name
        return parts?.url
    }
    var range: (start: Double, end: Double?)? {
        guard isFileURL, let fragment, fragment.hasPrefix("t=") else { return nil }
        let times = fragment.dropFirst(2).split(separator: ",").map { Double($0) ?? -1 }
        guard let start = times.first, start >= 0, start < 1e6 else { return nil }
        let end = times.count > 1 && times[1] > start && times[1] < 1e6 ? times[1] : nil
        return (start, end)
    }
    var song: Int? {
        guard isFileURL, let fragment, fragment.hasPrefix("song="), let number = Int(fragment.dropFirst(5)),
            (1...10_000).contains(number)
        else { return nil }
        return number - 1
    }
    var isRegularFile: Bool {
        (try? whole.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }
}

extension JSONEncoder {
    static var saved: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return encoder
    }
}

extension JSONDecoder {
    static var saved: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return decoder
    }
}
