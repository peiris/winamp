import Foundation

// The requests follow provider-netease and the lyrics search of cliamp (see Assets/cliamp-License.txt).
// NetEase hands out the sound itself, so playback needs no helper program.
struct NetEaseService {
    typealias Transport = (URLRequest) async throws -> (Data, HTTPURLResponse)

    struct Song {
        let track: Track
        let cover: URL?
    }
    struct List {
        let id: Int
        let name: String
    }
    struct Source {
        let url: URL
        let duration: Double
        let kbps: Int?
        let sampleRate: Int?
        // Part of a song that needs a membership.
        let isPreview: Bool
        let isPaid: Bool
    }
    enum Failure: LocalizedError, Equatable {
        case membership, purchase, unlicensed, unavailable(String)
        // The next song may still play after one of these.
        var concernsOneSong: Bool {
            if case .unavailable = self { return false }
            return true
        }
        var errorDescription: String? {
            switch self {
            case .membership: return "This song needs a NetEase VIP membership. If you have one, sign in from File → NetEase Cloud Music."
            case .purchase: return "This song has to be bought on NetEase Cloud Music first."
            case .unlicensed: return "NetEase Cloud Music can’t play this song. It may not be licensed where you are."
            case .unavailable(let reason): return reason
            }
        }
    }

    static let page = 50
    private static let batch = 200
    private static let connection = URLSession(configuration: .ephemeral)

    // The cookie of a signed-in account.
    var cookie = ""
    var transport: Transport = {
        try await Download.run($0, in: connection, limit: 20 << 20) { NetEase.owns($0) }
    }

    private struct Item: Decodable {
        struct Artist: Decodable { let name: String? }
        struct Album: Decodable {
            let name: String?
            let picUrl: String?
        }
        let id: Int
        let name: String?
        let dt: Double?
        let ar: [Artist]?
        let al: Album?

        var song: Song? {
            guard let name, !name.isEmpty else { return nil }
            let artists = (ar ?? []).compactMap(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
            var track = Track(NetEase(.song, id).url, title: artists.isEmpty ? name : artists + " - " + name)
            track.duration = dt.flatMap { $0 > 0 ? $0 / 1000 : nil }
            track.album = al?.name.flatMap { $0.isEmpty ? nil : $0 }
            return Song(track: track, cover: al?.picUrl.flatMap { NetEaseService.secure($0, adding: "param=600y600") })
        }
    }

    private struct Status: Decodable {
        let code: Int?
        enum CodingKeys: CodingKey { case code }
        // Some refusals write the code as text.
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            let text = try? values.decode(String.self, forKey: .code)
            code = (try? values.decode(Int.self, forKey: .code)) ?? text.flatMap { Int($0) }
        }
    }

    // NetEase still writes http in its addresses. Its servers answer both.
    private static func secure(_ text: String, adding query: String? = nil) -> URL? {
        guard var parts = URLComponents(string: text), parts.host != nil else { return nil }
        parts.scheme = "https"
        if let query { parts.query = query }
        return parts.url
    }

    private func read<Reply: Decodable>(_ path: String, _ fields: [String: String] = [:]) async throws -> Reply {
        var form = URLComponents()
        form.queryItems = fields.map { URLQueryItem(name: $0, value: $1) }
        var request = URLRequest(url: URL(string: "https://music.163.com/api/" + path)!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue(YouTubeMusic.agent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        if !cookie.isEmpty { request.setValue("MUSIC_U=\(cookie); os=pc", forHTTPHeaderField: "Cookie") }
        // A plus sign stands for a space in a form.
        request.httpBody = Data((form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        let (data, response) = try await transport(request)
        try Task.checkCancellation()
        guard response.statusCode == 200, let status = try? JSONDecoder().decode(Status.self, from: data) else {
            throw Failure.unavailable("NetEase Cloud Music is unavailable. Try again later.")
        }
        switch status.code {
        case 200: return try JSONDecoder().decode(Reply.self, from: data)
        case 404: throw Failure.unavailable("NetEase Cloud Music no longer has this.")
        case 301, 401: throw Failure.unavailable("NetEase Cloud Music shows this only to its owner. Sign in first.")
        default:
            throw Failure.unavailable("NetEase Cloud Music refused the request (\(status.code.map(String.init) ?? "no code")).")
        }
    }

    func search(_ text: String, from offset: Int = 0, limit: Int = page) async throws -> (songs: [Song], count: Int) {
        struct Reply: Decodable {
            struct Result: Decodable {
                let songs: [Item]?
                let songCount: Int?
            }
            let result: Result?
        }
        let reply: Reply = try await read(
            "cloudsearch/pc", ["s": text, "type": "1", "offset": String(offset), "limit": String(limit)])
        return ((reply.result?.songs ?? []).compactMap(\.song), reply.result?.songCount ?? 0)
    }

    func songs(_ ids: [Int]) async throws -> [Song] { try await items(ids).compactMap(\.song) }
    private func items(_ ids: [Int]) async throws -> [Item] {
        struct Reply: Decodable { let songs: [Item]? }
        var found: [Item] = []
        for start in stride(from: 0, to: ids.count, by: Self.batch) {
            let wanted = ids[start..<min(start + Self.batch, ids.count)].map { "{\"id\":\($0)}" }.joined(separator: ",")
            let reply: Reply = try await read("v3/song/detail", ["c": "[" + wanted + "]"])
            found += reply.songs ?? []
        }
        return found
    }

    func songs(of item: NetEase) async throws -> [Song] {
        switch item.kind {
        case .song: return try await songs([item.id])
        case .playlist: return try await playlist(item.id)
        case .album:
            struct Reply: Decodable { let songs: [Item]? }
            let reply: Reply = try await read("v1/album/\(item.id)")
            return (reply.songs ?? []).compactMap(\.song)
        }
    }

    // The reply names every song of the playlist but describes only the first ones.
    private func playlist(_ id: Int) async throws -> [Song] {
        struct Reply: Decodable {
            struct Entry: Decodable { let id: Int }
            struct Playlist: Decodable {
                let tracks: [Item]?
                let trackIds: [Entry]?
            }
            let playlist: Playlist?
        }
        let reply: Reply = try await read("v6/playlist/detail", ["id": String(id), "n": "100000", "s": "0"])
        let described = reply.playlist?.tracks ?? []
        let order = (reply.playlist?.trackIds ?? []).map(\.id)
        guard !order.isEmpty else { return described.compactMap(\.song) }
        var known = Dictionary(described.map { ($0.id, $0) }) { first, _ in first }
        var asked = Set(known.keys)
        for item in try await items(order.filter { asked.insert($0).inserted }) { known[item.id] = item }
        return order.compactMap { known[$0]?.song }
    }

    func lists(of user: Int) async throws -> [List] {
        struct Reply: Decodable {
            struct Playlist: Decodable {
                let id: Int
                let name: String?
                let specialType: Int?
            }
            let playlist: [Playlist]?
            let more: Bool?
        }
        var lists: [List] = []
        let size = 100
        for page in 0..<100 {
            let reply: Reply = try await read(
                "user/playlist", ["uid": String(user), "limit": String(size), "offset": String(page * size)])
            let found = reply.playlist ?? []
            lists += found.map {
                let name = ($0.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return List(id: $0.id, name: $0.specialType == 5 ? "Liked Songs" : name.isEmpty ? "Untitled Playlist" : name)
            }
            if found.isEmpty || reply.more != true { break }
        }
        return lists
    }

    // Nothing when the cookie belongs to nobody, or no longer does.
    func account() async throws -> (id: Int, name: String?)? {
        struct Reply: Decodable {
            struct Account: Decodable { let id: Int? }
            struct Profile: Decodable {
                let userId: Int?
                let nickname: String?
            }
            let account: Account?
            let profile: Profile?
        }
        let reply: Reply = try await read("nuser/account/get")
        guard let profile = reply.profile, let id = profile.userId ?? reply.account?.id, id > 0 else { return nil }
        return (id, profile.nickname)
    }

    func source(of song: Int) async throws -> Source {
        struct Reply: Decodable {
            struct Sound: Decodable {
                struct Preview: Decodable {
                    let start: Double?
                    let end: Double?
                }
                let url: String?
                let br: Int?
                let sr: Int?
                let time: Double?
                let fee: Int?
                let freeTrialInfo: Preview?
            }
            let data: [Sound]?
        }
        let reply: Reply = try await read(
            "song/enhance/player/url/v1", ["ids": "[\(song)]", "level": "exhigh", "encodeType": "mp3"])
        let sound = reply.data?.first
        guard let sound, let url = sound.url.flatMap({ Self.secure($0) }) else {
            switch sound?.fee {
            case 1: throw Failure.membership
            case 4: throw Failure.purchase
            default: throw Failure.unlicensed
            }
        }
        let preview = sound.freeTrialInfo.map { max(0, ($0.end ?? 0) - ($0.start ?? 0)) }
        return Source(
            url: url, duration: preview ?? (sound.time ?? 0) / 1000, kbps: sound.br.map { $0 / 1000 },
            sampleRate: sound.sr.flatMap { $0 > 0 ? $0 : nil }, isPreview: preview != nil, isPaid: [1, 4].contains(sound.fee))
    }

    // Timed lines in LRC form, or nothing for a song without words.
    func lyrics(of song: Int) async throws -> String {
        struct Reply: Decodable {
            struct Text: Decodable { let lyric: String? }
            let lrc: Text?
        }
        let reply: Reply = try await read("song/lyric", ["id": String(song), "lv": "1", "kv": "1", "tv": "-1"])
        return reply.lrc?.lyric ?? ""
    }
}
