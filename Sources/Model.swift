import AudioToolbox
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

struct Track: Codable, Equatable {
    var url: URL
    var title: String
    var duration: Double?
    var album: String?
    var video: Bool?
    var youtube: YouTube? { YouTube(url) }
    var location: String { url.isFileURL ? url.path : url.absoluteString }
    init(_ url: URL, title: String? = nil) {
        self.url = url
        let yt = YouTube(url)
        self.title =
            title
            ?? (yt.map { "YouTube • " + ($0.video ?? $0.list ?? "") }
                ?? (url.isFileURL
                    ? url.deletingPathExtension().lastPathComponent : url.host ?? url.absoluteString))
    }
    static func link(_ value: String) -> Track? {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        for domain in [
            "youtube.com/", "youtu.be/", "music.youtube.com/", "www.youtube.com/", "m.youtube.com/",
        ] where text.lowercased().hasPrefix(domain) { text = "https://" + text }
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()),
            url.host != nil,
            !YouTube.owns(url) || YouTube(url) != nil
        else { return nil }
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
        for old in ["winamp-mac", "WinAmp-mac"] {
            guard let frame = frames.removeValue(forKey: old) else { continue }
            if frames["winamp"] == nil { frames["winamp"] = frame }
        }
    }

    var theme = 0
    var skinSizes: [String: String]?
    var skinSounds: Bool?
    var evenVolume: Bool?
    var manualAdvance: Bool?
    var quietSongs: Bool?
    var milkdrop: Bool?
    var closedVideo: Bool?
    var lyrics: Bool?
    var scene: Int?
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
    static let audio = ["mp3", "wav", "m4a", "mp4", "aac", "flac", "aif", "aiff", "caf", "alac"] + ogg
    // Older versions of macOS can't decode these.
    private static let ogg: [String] = {
        var size: UInt32 = 0
        var list: Unmanaged<CFArray>?
        guard AudioFileGetGlobalInfoSize(kAudioFileGlobalInfo_AllExtensions, 0, nil, &size) == noErr,
            AudioFileGetGlobalInfo(kAudioFileGlobalInfo_AllExtensions, 0, nil, &size, &list) == noErr,
            let known = list?.takeRetainedValue() as? [String]
        else { return [] }
        return ["ogg", "oga", "opus"].filter(known.contains)
    }()
    static func parse(_ content: String, relativeTo file: URL) -> [Track] {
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
            if line.hasPrefix("#") { continue }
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
            if let link = Track.link(line) {
                result.append(Track(link.url, title: title))
            } else if file.isFileURL {
                if line.contains("\\"),
                    !FileManager.default.fileExists(
                        atPath: URL(fileURLWithPath: line, relativeTo: file.deletingLastPathComponent()).path)
                {
                    line = line.replacingOccurrences(of: "\\", with: "/")
                }
                let url =
                    line.hasPrefix("file://")
                    ? URL(string: line)
                    : URL(fileURLWithPath: line, relativeTo: file.deletingLastPathComponent()).absoluteURL
                if let url, url.isFileURL, isMedia(url) { result.append(Track(url, title: title)) }
            } else if let relative = URL(string: line, relativeTo: file)?.absoluteURL,
                let link = Track.link(relative.absoluteString)
            {
                result.append(Track(link.url, title: title))
            }
        }
        return result
    }
    static func read(_ url: URL) -> [Track] {
        if !url.isFileURL { return Track.link(url.absoluteString).map { [$0] } ?? [] }
        if url.hasDirectoryPath,
            let items = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles, .skipsPackageDescendants])
        {
            return items.compactMap { $0 as? URL }.filter { audio.contains($0.pathExtension.lowercased()) }
                .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }.map { Track($0) }
        }
        if ["m3u", "m3u8", "pls"].contains(url.pathExtension.lowercased()) {
            guard let data = try? Data(contentsOf: url) else { return [] }
            return parse(text(data), relativeTo: url)
        }
        return isMedia(url) ? [Track(url)] : []
    }
    private static func isMedia(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return audio.contains(ext) || UTType(filenameExtension: ext)?.conforms(to: .audiovisualContent) == true
    }
    // Winamp saves .m3u and .pls files in the Windows ANSI code page.
    static func text(_ data: Data) -> String {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252)
            ?? String(decoding: data, as: UTF8.self)
    }
    static func write(_ tracks: [Track]) -> String {
        "#EXTM3U\n"
            + tracks.map {
                "#EXTINF:\($0.duration.map(wholeSeconds) ?? -1),"
                    + $0.title.components(separatedBy: .newlines).joined(separator: " ") + "\n\($0.url.absoluteString)\n"
            }.joined()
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
    var isRegularFile: Bool {
        (try? resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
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
