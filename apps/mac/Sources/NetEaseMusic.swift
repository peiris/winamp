import AppKit
import WebKit

struct NetEaseAccount: Codable, Equatable {
    var id: Int
    var name: String?
    // Without a sign-in, only the public playlists of this profile are shown.
    var signedIn: Bool
}

final class NetEaseMusic: NSObject, WKHTTPCookieStoreObserver {
    static let section = "NetEase Cloud Music"
    static let signIn = "netease:signIn"
    private static let prefix = "netease:"
    private static let charts = [
        (3_778_678, "Hot Songs"), (3_779_629, "New Songs"), (19_723_756, "Rising Songs"), (2_884_035, "Original Songs"),
    ].map { NetEaseService.List(id: $0.0, name: $0.1) }

    private var lists: [NetEaseService.List] = []
    private var contents: [String: (loaded: Date, tracks: [Track])] = [:]
    private var messages: [String: String] = [:]
    private var loading = Set<String>()
    private var covers: [Int: URL] = [:]

    var account: NetEaseAccount? { app.catalog.store.netease }
    var items: [(id: String, name: String)] {
        (Self.charts + lists).map { (id: Self.prefix + String($0.id), name: $0.name) }
            + (account == nil ? [(id: Self.signIn, name: "Sign In…")] : [])
    }
    func owns(_ section: String) -> Bool { section == Self.section || section.hasPrefix(Self.prefix) }
    private func playlist(_ section: String) -> NetEase? {
        section.hasPrefix(Self.prefix) ? Int(section.dropFirst(Self.prefix.count)).map { NetEase(.playlist, $0) } : nil
    }
    func tracks(in section: String) -> [Track] {
        guard section == Self.section else { return contents[section]?.tracks ?? [] }
        return results ?? app.prefs.recent.filter { $0.netease != nil }
    }
    func message(in section: String) -> String {
        guard section == Self.section else { return messages[section] ?? "Loading the playlist…" }
        return results == nil ? "Search for a song above, or pick a playlist on the left" : searchMessage
    }

    @MainActor private func service() async -> NetEaseService {
        if cookie == nil {
            let saved = account?.signedIn == true ? await savedCookie()?.value ?? "" : ""
            cookie = cookie ?? saved
        }
        return NetEaseService(cookie: cookie ?? "")
    }
    private func remember(_ songs: [NetEaseService.Song]) -> [Track] {
        for song in songs { if let id = song.track.netease?.id, let cover = song.cover { covers[id] = cover } }
        return songs.map(\.track)
    }

    // Charts change every day, so an old copy is read again.
    func open(_ section: String, again: Bool = false) {
        guard !app.testing, playlist(section) != nil else { return }
        if !again, let old = contents[section], -old.loaded.timeIntervalSinceNow < 3600 { return }
        guard loading.insert(section).inserted else { return }
        messages[section] = nil
        Task { @MainActor in
            defer { loading.remove(section) }
            do {
                _ = try await load(section)
                messages[section] = "This playlist has no songs"
            } catch { messages[section] = error.localizedDescription }
            app.refresh()
        }
    }
    @MainActor private func load(_ section: String) async throws -> [Track] {
        guard let list = playlist(section) else { return [] }
        let tracks = try await self.tracks(of: list)
        contents[section] = (Date(), tracks)
        return tracks
    }
    @MainActor func tracks(of item: NetEase) async throws -> [Track] {
        remember(try await service().songs(of: item))
    }
    func queue(_ section: String, replace: Bool) {
        Task { @MainActor in
            do {
                let ready = contents[section]?.tracks ?? []
                let tracks = ready.isEmpty ? try await load(section) : ready
                app.add(tracks, replace: replace)
            } catch { app.flash(error.localizedDescription, seconds: 4) }
        }
    }

    @MainActor func cover(of song: NetEase) async -> URL? {
        guard song.kind == .song else { return nil }
        if covers[song.id] == nil, let found = try? await service().songs([song.id]) { _ = remember(found) }
        return covers[song.id]
    }
    @MainActor func source(of song: NetEase) async throws -> NetEaseService.Source {
        try await service().source(of: song.id)
    }
    @MainActor func lyrics(of song: NetEase) async throws -> String { try await service().lyrics(of: song.id) }
    @MainActor func matches(_ text: String) async throws -> [Track] {
        remember(try await service().search(text, limit: 10).songs)
    }

    // Search results

    private(set) var results: [Track]?
    private var searchMessage = ""
    private var query = ""
    private var place = 0
    private(set) var hasMore = false

    func clearResults() {
        results = nil
        hasMore = false
    }
    func beginSearch() {
        results = []
        hasMore = false
        searchMessage = "Searching NetEase Cloud Music…"
    }
    func endSearch(_ message: String) { searchMessage = message }
    @MainActor func search(_ text: String) async throws {
        (query, place) = (text, 0)
        try await loadMore()
    }
    @MainActor func loadMore() async throws {
        let found = try await service().search(query, from: place)
        try Task.checkCancellation()
        place += NetEaseService.page
        hasMore = !found.songs.isEmpty && place < found.count
        var seen = Set((results ?? []).map(\.url))
        results = (results ?? []) + remember(found.songs).filter { seen.insert($0.url).inserted }
    }

    // Account. The lockdown keeps the player out of the cookies of other browsers, so people sign in here.
    // WebKit keeps the cookie, apart from the pages of the Minibrowser.

    private var cookie: String?
    private var window: AmpWindow?
    private var checking = false
    static let storage = UUID(uuidString: "6E657465-6173-4D75-9369-632D77616D70")!
    private lazy var pages = WKWebsiteDataStore(forIdentifier: Self.storage)
    private static let home = URL(string: "https://music.163.com/#/login")!

    func restore() {
        if account != nil { Task { @MainActor in await loadLists() } }
    }
    @MainActor private func loadLists() async {
        guard let person = account else { return }
        if person.signedIn {
            // No answer says nothing about the account. An empty one means that the sign-in is over.
            do {
                if try await service().account() == nil {
                    cookie = ""
                    app.catalog.store.netease?.signedIn = false
                    app.flash("Sign in to NetEase Cloud Music again", seconds: 4)
                }
            } catch {}
        }
        do {
            let found = try await service().lists(of: person.id)
            guard account?.id == person.id else { return }
            lists = found.filter { list in !Self.charts.contains { $0.id == list.id } }
        } catch { app.flash(error.localizedDescription, seconds: 4) }
        app.refresh()
    }
    func reload(_ section: String) {
        open(section, again: true)
        restore()
    }

    func showSignIn() {
        if let window, window.isVisible {
            window.orderOut(nil)
            return
        }
        let size = NSSize(width: 900, height: 640)
        let window = window ?? AmpWindow("NetEase Sign In", size)
        if self.window == nil {
            window.contentView = BrowserView(
                frame: R(origin: .zero, size: size), store: pages, title: "NETEASE SIGN IN", close: "neteaseSignIn",
                start: Self.home)
            pages.httpCookieStore.add(self)
            self.window = window
        }
        window.center()
        (window.contentView as? BrowserView)?.open(Self.home)
        window.makeKeyAndOrderFront(nil)
    }
    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { @MainActor in await finishSignIn() }
    }
    @MainActor private func savedCookie() async -> HTTPCookie? {
        await pages.httpCookieStore.allCookies().first {
            $0.name == "MUSIC_U" && !$0.value.isEmpty && ("." + $0.domain).hasSuffix(".163.com")
        }
    }
    // WebKit forgets a cookie without an end date when the player quits.
    @MainActor func keep(_ cookie: HTTPCookie) async {
        guard cookie.isSessionOnly, var fields = cookie.properties else { return }
        fields[.discard] = nil
        fields[.expires] = Date().addingTimeInterval(180 * 86400)
        if let lasting = HTTPCookie(properties: fields) { await pages.httpCookieStore.setCookie(lasting) }
    }
    @MainActor private func finishSignIn() async {
        guard window?.isVisible == true, !checking else { return }
        guard let saved = await savedCookie(), saved.value != cookie, !checking else { return }
        let found = saved.value
        checking = true
        defer { checking = false }
        guard let person = try? await NetEaseService(cookie: found).account() else { return }
        cookie = found
        await keep(saved)
        app.catalog.store.netease = NetEaseAccount(id: person.id, name: person.name, signedIn: true)
        window?.orderOut(nil)
        app.flash("Signed in" + (person.name.map { " as " + $0 } ?? ""), seconds: 4)
        await loadLists()
    }
    func signOut() {
        forgetProfile()
        cookie = ""
        pages.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
        app.flash("Signed out of NetEase Cloud Music")
    }
    func forgetProfile() {
        for list in lists { contents[Self.prefix + String(list.id)] = nil }
        lists = []
        app.catalog.store.netease = nil
        let kept = items.map(\.id)
        if app.library.section.hasPrefix(Self.prefix), !kept.contains(app.library.section) { app.library.choose(Self.section) }
        app.refresh()
    }
    // Takes the number of a profile or the address of its page.
    func showProfile(_ text: String) {
        let address = text.firstMatch(of: /[?&]id=(\d+)/)?.1
        guard let id = Int(address ?? text[...]), id > 0 else {
            app.flash("That isn’t a NetEase profile", seconds: 4)
            return
        }
        app.catalog.store.netease = NetEaseAccount(id: id, name: nil, signedIn: false)
        restore()
    }
}
