import AppKit

struct Podcast: Codable {
    var feed: URL
    var title: String
    var image: URL?
    var episodes: [Track] = []
    var dates: [String: Double] = [:]
}

private final class FeedReader: NSObject, XMLParserDelegate {
    var podcast: Podcast
    private var text = ""
    private var inItem = false
    private var title = "", length = "", date = ""
    private var audio: URL?
    private let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    init(_ feed: URL) { podcast = Podcast(feed: feed, title: "") }
    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        text = ""
        switch name {
        case "item":
            inItem = true
            title = ""
            length = ""
            date = ""
            audio = nil
        case "enclosure":
            let type = attributes["type"] ?? "audio/"
            if inItem, audio == nil, type.hasPrefix("audio") || type.hasPrefix("video") {
                audio = attributes["url"].flatMap { URL(string: $0) }
            }
        case "itunes:image":
            if !inItem { podcast.image = attributes["href"].flatMap { URL(string: $0) } ?? podcast.image }
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(decoding: block, as: UTF8.self) }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        guard inItem else {
            if name == "title", podcast.title.isEmpty { podcast.title = String(value.prefix(1000)) }
            return
        }
        switch name {
        case "title": title = value
        case "itunes:duration": length = value
        case "pubDate": date = value
        case "item":
            inItem = false
            guard podcast.episodes.count < 1000, let audio, ["http", "https"].contains(audio.scheme?.lowercased()) else { return }
            var track = Track(audio, title: title.isEmpty ? "Episode" : String(title.prefix(1000)))
            let seconds = length.split(separator: ":").reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
            if seconds > 0, seconds < 1e8 { track.duration = seconds }
            for format in ["EEE, d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "d MMM yyyy HH:mm:ss Z"] {
                formatter.dateFormat = format
                if let day = formatter.date(from: date) {
                    podcast.dates[track.location] = day.timeIntervalSince1970
                    break
                }
            }
            podcast.episodes.append(track)
        default: break
        }
    }
}

extension Catalog {
    func podcast(owning track: Track) -> Podcast? {
        guard !store.podcasts.isEmpty, !track.url.isFileURL, track.youtube == nil else { return nil }
        return store.podcasts.first { $0.dates[track.location] != nil || $0.episodes.contains { $0.url == track.url } }
    }

    private static func read(_ feed: URL) async throws -> Podcast {
        var request = URLRequest(url: feed, timeoutInterval: 30)
        request.setValue("winamp/1.0", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await Download.run(request, limit: 50_000_000)
        let reader = FeedReader(feed)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse() || !reader.podcast.episodes.isEmpty, !reader.podcast.title.isEmpty else {
            throw TagFailure("This address is not a podcast feed.")
        }
        return reader.podcast
    }

    func subscribe(_ feed: URL) {
        if store.podcasts.contains(where: { $0.feed == feed }) {
            app.library.choose("podcast:" + feed.absoluteString)
            return
        }
        app.flash("Adding podcast…", seconds: 30)
        Task { @MainActor in
            do {
                let podcast = try await Self.read(feed)
                self.store.podcasts.append(podcast)
                app.flash("Added " + podcast.title, seconds: 3)
                app.library.choose("podcast:" + feed.absoluteString)
            } catch { app.flash(error.localizedDescription, seconds: 5) }
        }
    }
    func refreshPodcasts() {
        guard !app.testing else { return }
        for feed in store.podcasts.map(\.feed) {
            Task { @MainActor in
                guard let fresh = try? await Self.read(feed),
                    let i = self.store.podcasts.firstIndex(where: { $0.feed == feed })
                else { return }
                self.store.podcasts[i] = fresh
                app.refresh()
            }
        }
    }
    func searchPodcasts(_ text: String) async throws -> [Track] {
        struct Reply: Decodable {
            struct Item: Decodable { let collectionName: String?, artistName: String?, feedUrl: String? }
            let results: [Item]
        }
        let reply: Reply = try await itunes(["media": "podcast", "limit": "50", "term": text])
        return reply.results.compactMap { item in
            guard let name = item.collectionName, let feed = item.feedUrl.flatMap({ URL(string: $0) }) else {
                return nil
            }
            var track = Track(feed, title: name)
            track.album = item.artistName
            return track
        }
    }
}
