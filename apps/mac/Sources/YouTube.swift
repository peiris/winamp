import Foundation

// Anonymous requests and renderer names follow ytms/YTMKit (see Assets/ytms-License.txt).
// Keep playback URLs in memory only. The queue always stores the public watch link.
actor YouTubeMusic {
    private let session = URLSession(configuration: .ephemeral)
    private var visitor = ""
    private var version = "1.20261130.07.00"
    private var refreshed = Date.distantPast
    private let origin = "https://music.youtube.com"
    static let agent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    struct Failure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }
    struct PlaybackSource {
        let audio: URL?
        let hls: URL?
        let title: String
        let duration: Double
        let kbps: Int?
        let sampleRate: Int?
        let loudness: Double?
        let isVideo: Bool
    }
    private struct JSON {
        let value: Any?
        init(_ value: Any?) { self.value = value }
        subscript(_ key: String) -> JSON { JSON((value as? [String: Any])?[key]) }
        var string: String? { value as? String }
        var items: [JSON] { (value as? [Any] ?? []).map(JSON.init) }
        var runs: String { self["runs"].items.compactMap { $0["text"].string }.joined() }
    }

    // YouTube refuses every audio link of some anonymous sessions, so a new session is needed.
    func freshSource(_ video: String) async throws -> PlaybackSource {
        refreshed = .distantPast
        return try await source(video)
    }

    private func configure() async throws {
        if -refreshed.timeIntervalSinceNow < 3600 { return }
        var request = URLRequest(url: URL(string: origin)!, timeoutInterval: 10)
        request.httpShouldHandleCookies = false
        request.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: request)
        let page = String(decoding: data, as: UTF8.self)
        func setting(_ name: String) -> String? {
            let pattern = "\"" + name + "\"\\s*:\\s*\"([^\"\\n]+)\""
            guard let regex = try? NSRegularExpression(pattern: pattern),
                let match = regex.firstMatch(in: page, range: NSRange(page.startIndex..., in: page)),
                let range = Range(match.range(at: 1), in: page)
            else { return nil }
            return String(page[range])
        }
        visitor = setting("VISITOR_DATA") ?? ""
        version =
            setting("INNERTUBE_CLIENT_VERSION") ?? setting("INNERTUBE_CONTEXT_CLIENT_VERSION") ?? version
        refreshed = Date()
    }

    private func request(_ endpoint: String, _ params: [String: String]) async throws -> JSON {
        try await configure()
        try Task.checkCancellation()
        let player = endpoint == "player"
        let host = player ? "https://www.youtube.com" : origin
        let release = player ? "1.02" : version
        var client = [
            "clientName": player ? "VISIONOS" : "WEB_REMIX", "clientVersion": release,
            "hl": "en", "gl": Locale.current.region?.identifier ?? "US", "userAgent": Self.agent,
        ]
        if player {
            client["deviceMake"] = "Apple"
            client["deviceModel"] = "RealityDevice17,1"
            client["osName"] = "visionOS"
            client["osVersion"] = "26.5.23O471"
        } else {
            client["platform"] = "DESKTOP"
        }
        var req = URLRequest(
            url: URL(string: host + "/youtubei/v1/" + endpoint + "?prettyPrint=false")!, timeoutInterval: 16)
        req.httpMethod = "POST"
        req.httpShouldHandleCookies = false
        req.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(host, forHTTPHeaderField: "Origin")
        req.setValue(player ? "101" : "67", forHTTPHeaderField: "X-YouTube-Client-Name")
        req.setValue(release, forHTTPHeaderField: "X-YouTube-Client-Version")
        if !visitor.isEmpty {
            client["visitorData"] = visitor
            req.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        var body: [String: Any] = params
        body["context"] = ["client": client]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: req)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw Failure("YouTube is unavailable. Try again later.")
        }
        let result = JSON(try JSONSerialization.jsonObject(with: data))
        if visitor.isEmpty { visitor = result["responseContext"]["visitorData"].string ?? "" }
        return result
    }

    enum Filter: String, CaseIterable {
        case songs = "Songs"
        case videos = "Videos"
        var params: String {
            switch self {
            case .songs: return "EgWKAQIIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
            case .videos: return "EgWKAQIQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
            }
        }
    }
    func suggestions(_ query: String) async throws -> [String] {
        let result = try await request("music/get_search_suggestions", ["input": query])
        // YouTube answers some sessions with ordinary music shelves in place of its suggestion sections.
        let shelves = result["contents"].items.flatMap { section in
            [section["searchSuggestionsSectionRenderer"]]
                + section["sectionListRenderer"]["contents"].items.map { $0["musicShelfRenderer"] }
        }
        let rows = shelves.flatMap { $0["contents"].items }.filter { $0["searchSuggestionRenderer"].value != nil }
        return rows.map { row in
            let suggestion = row["searchSuggestionRenderer"]["suggestion"]
            return suggestion["simpleText"].string ?? suggestion.runs
        }
    }

    func search(_ query: String, filter: Filter) async throws -> (items: [Track], next: String?) {
        let result = try await request("search", ["query": query, "params": filter.params])
        let tabs = result["contents"]["tabbedSearchResultsRenderer"]["tabs"].items
        guard let content = tabs.first?["tabRenderer"]["content"] else {
            throw Failure("YouTube returned an unreadable search response.")
        }
        var seen = Set<URL>()
        return (
            Self.tracks(in: content).filter { seen.insert($0.url).inserted },
            Self.page(result, in: content).next
        )
    }

    func moreResults(_ token: String) async throws -> (items: [Track], next: String?) {
        Self.page(try await request("search", ["continuation": token]))
    }

    func playlist(_ list: String) async throws -> [Track] {
        var body = ["browseId": "VL" + list]
        var songs = [Track]()
        var visited = Set<String>()
        while true {
            let page = try await request("browse", body)
            let result = Self.page(
                page, in: page["contents"]["twoColumnBrowseResultsRenderer"]["secondaryContents"])
            songs.append(contentsOf: result.items)
            guard let token = result.next, !token.isEmpty, visited.insert(token).inserted else { break }
            body = ["continuation": token]
        }
        guard !songs.isEmpty else { throw Failure("No playable items in this YouTube playlist.") }
        return songs
    }

    // Keep duplicates, but never pull suggestions from the other shelves into the queue.
    private static func page(_ page: JSON, in main: JSON = JSON(nil)) -> (items: [Track], next: String?) {
        let sections = main["sectionListRenderer"]["contents"].items
        let continuation = page["continuationContents"]
        let shelves =
            sections.flatMap { [$0["musicPlaylistShelfRenderer"], $0["musicShelfRenderer"]] }
            + [continuation["musicPlaylistShelfContinuation"], continuation["musicShelfContinuation"]]
        let shelf = shelves.first { $0.value != nil }
        let actions = page["onResponseReceivedActions"].items
        let rows =
            shelf?["contents"].items
            ?? actions.flatMap { $0["appendContinuationItemsAction"]["continuationItems"].items }
        let token =
            shelf?["continuations"].items.first?["nextContinuationData"]["continuation"].string
            ?? rows.last?["continuationItemRenderer"]["continuationEndpoint"]["continuationCommand"]["token"]
            .string
        return (rows.flatMap { tracks(in: $0) }, token)
    }
    // Walk only the result shelves. Menus and suggested actions also contain video IDs.
    private static func tracks(in node: JSON) -> [Track] {
        for kind in ["musicResponsiveListItemRenderer", "musicCardShelfRenderer"] {
            let row = node[kind]
            if row.value != nil { return track(row).map { [$0] } ?? [] }
        }
        for key in [
            "sectionListRenderer", "musicPlaylistShelfRenderer", "musicShelfRenderer",
            "itemSectionRenderer", "contents",
        ] {
            if node[key].value != nil { return tracks(in: node[key]) }
        }
        return node.items.flatMap { tracks(in: $0) }
    }

    private static func track(_ row: JSON) -> Track? {
        let columns = row["flexColumns"].items.map {
            $0["musicResponsiveListItemFlexColumnRenderer"]["text"].runs
        }
        let title = columns.first ?? row["title"].runs
        let play = row["overlay"]["musicItemThumbnailOverlayRenderer"]["content"]["musicPlayButtonRenderer"]
        let kinds = [
            play["playNavigationEndpoint"], row["onTap"], row["navigationEndpoint"],
            row["flexColumns"].items.first?["musicResponsiveListItemFlexColumnRenderer"]["text"]["runs"].items.first?[
                "navigationEndpoint"] ?? JSON(nil),
        ].compactMap {
            $0["watchEndpoint"]["watchEndpointMusicSupportedConfigs"]["watchEndpointMusicConfig"]["musicVideoType"]
                .string
        }
        let id =
            row["playlistItemData"]["videoId"].string ?? row["onTap"]["watchEndpoint"]["videoId"].string
            ?? row["navigationEndpoint"]["watchEndpoint"]["videoId"].string
        guard let id, id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
            let url = URL(string: "https://music.youtube.com/watch?v=" + id), !title.isEmpty
        else { return nil }
        let details = columns.dropFirst().first ?? row["subtitle"].runs
        var fields = details.components(separatedBy: " • ")
        if let kind = fields.first, ["Song", "Video", "Episode"].contains(kind) { fields.removeFirst() }
        let artist = fields.first ?? ""
        var track = Track(url, title: artist.isEmpty ? title : artist + " - " + title)
        track.video = kinds.first.map { $0 != "MUSIC_VIDEO_TYPE_ATV" }
        if track.video != true, fields.count > 2 || (fields.count == 2 && row["fixedColumns"].value != nil) {
            track.album = fields[1]
        }
        let fixed = row["fixedColumns"].items.first?["musicResponsiveListItemFixedColumnRenderer"]["text"]
            .runs
        if let time = fixed ?? fields.last,
            time.range(of: "^[0-9]{1,3}(:[0-9]{2}){1,2}$", options: .regularExpression) != nil
        {
            track.duration = time.split(separator: ":").reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
        }
        return track
    }

    func source(_ video: String) async throws -> PlaybackSource {
        try await configure()
        let sent = visitor
        var result = try await request("player", ["videoId": video])
        // YouTube answers a request without a visitor ID with "Sign in to confirm you're not a bot".
        // That answer carries a new visitor ID, and the same request with it plays.
        if result["playabilityStatus"]["status"].string == "LOGIN_REQUIRED",
            let issued = result["responseContext"]["visitorData"].string, !issued.isEmpty, issued != sent
        {
            visitor = issued
            result = try await request("player", ["videoId": video])
        }
        let status = result["playabilityStatus"]
        guard status["status"].string == "OK" else {
            throw Failure(status["reason"].string ?? "YouTube declined playback of this item.")
        }
        let details = result["videoDetails"]
        guard details["videoId"].string == video else { throw Failure("YouTube returned a different video.") }
        let streams = result["streamingData"]
        func mediaURL(_ raw: JSON) -> URL? {
            guard let text = raw.string, let url = URL(string: text), url.scheme == "https",
                let host = url.host, host.hasSuffix(".googlevideo.com") || host.hasSuffix(".youtube.com")
            else { return nil }
            return url
        }
        let formats = streams["adaptiveFormats"].items.filter {
            $0["itag"].value as? Int == 140 && $0["mimeType"].string?.hasPrefix("audio/mp4") == true
                && $0["drmFamilies"].value == nil
        }
        // Prefer the original soundtrack over any alternative language tracks.
        let original = formats.first { format in
            guard var tags = format["xtags"].string else { return false }
            tags = tags.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            tags += String(repeating: "=", count: (4 - tags.count % 4) % 4)
            return Data(base64Encoded: tags)?.range(of: Data("original".utf8)) != nil
        }
        let preferred =
            original ?? formats.first { $0["audioTrack"]["audioIsDefault"].value as? Bool == true }
            ?? formats.first
        let live = details["isLive"].value as? Bool == true
        let audio = live ? nil : preferred.flatMap { mediaURL($0["url"]) }
        let hls = mediaURL(streams["hlsManifestUrl"])
        guard audio != nil || hls != nil else { throw Failure("YouTube did not offer a compatible stream.") }
        let length = Double(preferred?["approxDurationMs"].string ?? "").map { $0 / 1000 }
        let bitrate = preferred?["averageBitrate"].value as? Int ?? preferred?["bitrate"].value as? Int
        return PlaybackSource(
            audio: audio, hls: hls, title: details["title"].string ?? "",
            duration: live ? 0 : (length ?? Double(details["lengthSeconds"].string ?? "0") ?? 0),
            kbps: bitrate.map { $0 / 1000 }, sampleRate: Int(preferred?["audioSampleRate"].string ?? ""),
            loudness: result["playerConfig"]["audioConfig"]["loudnessDb"].value as? Double,
            isVideo: details["author"].string?.hasSuffix(" - Topic") == false)
    }
}
