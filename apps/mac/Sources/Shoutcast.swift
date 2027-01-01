import Foundation

/// The public SHOUTcast directory. Its stations play through a short playlist that names their servers.
enum Shoutcast {
    struct Station {
        let track: Track, details: String
    }
    private struct Listing: Decodable {
        let ID: Int
        let Name: String?, Format: String?, Genre: String?, CurrentTrack: String?
        let Bitrate: Int?
    }
    static func servers(of station: URL) async throws -> [URL] {
        let list = Playlist.text(try await Download.data(from: station, limit: 100_000))
        return Playlist.parse(list, relativeTo: station).prefix(3).map(\.url)
    }
    static func owns(_ url: URL) -> Bool { url.host?.lowercased() == "yp.shoutcast.com" }

    /// The directory has no genre listing of its own, so the names come from the menu on its front page.
    static func genres() async throws -> [String: [String]] {
        var request = URLRequest(url: URL(string: "https://directory.shoutcast.com/")!, timeoutInterval: 15)
        request.setValue("Winamp/1.0", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await Download.run(request, limit: 2_000_000)
        let page = String(decoding: data, as: UTF8.self)
        var names = [Int: String]()
        var children: [(name: String, parent: Int)] = []
        for match in page.matches(of: /loadStationsByGenre\('((?:[^'\\]|\\.)*)', (\d+), (\d+)\)/) {
            guard let id = Int(match.2), let parent = Int(match.3),
                let name = try? JSONDecoder().decode(String.self, from: Data("\"\(match.1)\"".utf8))
            else { continue }
            if parent == 0 { names[id] = name } else { children.append((name, parent)) }
        }
        var genres = Dictionary(names.values.map { ($0, [String]()) }) { first, _ in first }
        for child in children {
            if let parent = names[child.parent] { genres[parent]?.append(child.name) }
        }
        return genres
    }
    static func stations(matching text: String, genre: String? = nil) async throws -> [Station] {
        let path = genre != nil ? "Home/BrowseByGenre" : text.isEmpty ? "Home/Top" : "Search/UpdateSearch"
        var request = URLRequest(url: URL(string: "https://directory.shoutcast.com/" + path)!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Winamp/1.0", forHTTPHeaderField: "User-Agent")
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        request.httpBody = Data(
            ((genre == nil ? "query=" : "genrename=") + ((genre ?? text).addingPercentEncoding(withAllowedCharacters: allowed) ?? "")).utf8)
        let (data, response) = try await Download.run(request, limit: 5_000_000)
        guard response.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode([Listing].self, from: data).prefix(500).compactMap { station in
            guard let url = URL(string: "https://yp.shoutcast.com/sbin/tunein-station.pls?id=\(station.ID)") else {
                return nil
            }
            func line(_ text: String?) -> String {
                String((text ?? "").components(separatedBy: .controlCharacters).joined(separator: " ").prefix(200))
                    .trimmingCharacters(in: .whitespaces)
            }
            let name = line(station.Name)
            var track = Track(url, title: name.isEmpty ? "Station \(station.ID)" : name)
            let isTV = station.Format == "video/nsv"
            let rate = station.Bitrate.flatMap { $0 > 0 ? "\($0) kbps" : nil }
            track.video = isTV ? true : nil
            let details = [isTV ? "TV" : nil, rate, line(station.Genre), line(station.CurrentTrack)]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
            return Station(track: track, details: details)
        }
    }
}
