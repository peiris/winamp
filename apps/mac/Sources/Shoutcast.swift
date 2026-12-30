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

    static func stations(matching text: String) async throws -> [Station] {
        var request = URLRequest(
            url: URL(string: "https://directory.shoutcast.com/" + (text.isEmpty ? "Home/Top" : "Search/UpdateSearch"))!,
            timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Winamp/1.0", forHTTPHeaderField: "User-Agent")
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        request.httpBody = Data(("query=" + (text.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")).utf8)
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
