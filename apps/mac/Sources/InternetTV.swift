import Foundation

/// Free channels from the public iptv-org directory, and the stations that still send NSV video on SHOUTcast.
enum InternetTV {
    static let section = "Internet TV"
    struct Channel {
        let track: Track, country: String, categories: [String], details: String
    }
    private struct Stream: Decodable {
        let channel: String?, title: String?, url: String, quality: String?, user_agent: String?, referrer: String?
        let labels: [String]?
    }
    private struct Listing: Decodable {
        let id: String, country: String?, categories: [String]?, is_nsfw: Bool?
    }
    // Some channels answer only a request that names the page or browser they expect.
    static var headers = [URL: [String: String]]()

    static func channels() async throws -> (list: [Channel], headers: [URL: [String: String]]) {
        let api = "https://iptv-org.github.io/api/"
        async let streamData = Download.data(from: URL(string: api + "streams.json")!, limit: 40_000_000)
        async let listingData = Download.data(from: URL(string: api + "channels.json")!, limit: 80_000_000)
        let streams = try JSONDecoder().decode([Stream].self, from: try await streamData)
        let listings = Dictionary(
            try JSONDecoder().decode([Listing].self, from: try await listingData).map { ($0.id, $0) }
        ) { first, _ in first }
        var countries = [String: String]()
        var seen = Set<URL>()
        var headers = [URL: [String: String]]()
        var list: [Channel] = []
        for stream in streams {
            let listing = stream.channel.flatMap { listings[$0] }
            guard listing?.is_nsfw != true, let url = URL(string: stream.url),
                ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil,
                // Neither the system player nor the decoders read DASH.
                url.pathExtension.lowercased() != "mpd", seen.insert(url).inserted
            else { continue }
            let name = String(
                (stream.title ?? "").components(separatedBy: .controlCharacters).joined(separator: " ").prefix(200)
            ).trimmingCharacters(in: .whitespaces)
            var country = ""
            if let code = listing?.country?.uppercased(), !code.isEmpty {
                // The directory writes UK where the standard code is GB.
                let region = code == "UK" ? "GB" : code
                country = countries[region] ?? Locale.current.localizedString(forRegionCode: region) ?? code
                countries[region] = country
            }
            let categories = (listing?.categories ?? []).map(\.capitalized)
            var track = Track(url, title: name.isEmpty ? stream.channel ?? url.host ?? "Channel" : name)
            track.video = true
            let details = ([country] + categories + [stream.quality ?? ""] + (stream.labels ?? []))
                .filter { !$0.isEmpty }.joined(separator: ", ")
            list.append(Channel(track: track, country: country, categories: categories, details: details))
            var fields = [String: String]()
            if let agent = stream.user_agent, !agent.isEmpty { fields["User-Agent"] = agent }
            if let referrer = stream.referrer, !referrer.isEmpty { fields["Referer"] = referrer }
            if !fields.isEmpty { headers[url] = fields }
        }
        for word in ["tv", "nsv"] {
            for station in (try? await Shoutcast.stations(matching: word)) ?? []
            where station.track.video == true && seen.insert(station.track.url).inserted {
                list.append(
                    Channel(
                        track: station.track, country: "", categories: ["SHOUTcast"],
                        details: "SHOUTcast " + station.details))
            }
        }
        list.sort { $0.track.title.localizedStandardCompare($1.track.title) == .orderedAscending }
        return (list, headers)
    }
}
