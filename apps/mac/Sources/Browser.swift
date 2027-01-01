import AppKit
import WebKit

final class BrowserView: Surface, WKNavigationDelegate, NSTextFieldDelegate {
    static let home = URL(string: "https://winampformac.com/")!
    private let web: WKWebView
    private let address = NSTextField()
    private let title: String
    private let close: String
    private let start: URL

    init(
        frame: R, store: WKWebsiteDataStore = .nonPersistent(), title: String = "MINIBROWSER", close: String = "browser",
        start: URL = home
    ) {
        self.start = start
        self.title = title
        self.close = close
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = store
        setup.mediaTypesRequiringUserActionForPlayback = .all
        web = WKWebView(frame: .zero, configuration: setup)
        super.init(frame: frame)
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        address.isBordered = false
        address.focusRingType = .none
        address.font = .systemFont(ofSize: 11)
        address.textColor = .white
        address.backgroundColor = NSColor(srgb: 0x0a1326)
        address.drawsBackground = true
        address.placeholderString = "Address or search"
        address.delegate = self
        address.target = self
        address.action = #selector(go)
        address.cell?.usesSingleLineMode = true
        address.cell?.isScrollable = true
        addSubview(web)
        addSubview(address)
    }
    required init?(coder: NSCoder) { nil }
    override func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        (window as? AmpWindow)?.resize(NSSize(width: max(300, width), height: max(180, height)))
    }
    override func paint() {
        if SkinTheme.current.paint("window", "video", in: content, colors: [.display]) == .none {
            let enclosure = rounded(content.insetBy(dx: 0.45, dy: 0.45), corner(8.65))
            enclosure.metal([0x0d1f49, 0x163268, 0x132958], .display)
            enclosure.edge(NSColor(0x0a1326), 0.9)
            Hardware.glass.draw(content, radius: corner(9.1))
        }
        titlebar(title, close)
        button("left", "", R(9, 26, 20, 18), enabled: web.canGoBack)
        button("right", "", R(31, 26, 20, 18), enabled: web.canGoForward)
        button("reload", web.isLoading ? "Stop" : "Reload", R(54, 26, 58, 18))
        button("home", "Home", R(115, 26, 50, 18))
        hit("address", R(169, 26, max(40, w - 178), 18))
        hit("page", R(9, 48, w - 18, h - 64))
        grip(R(w - 20.5, h - 20.5, 20.5, 20.5))
        hit("resize", R(w - 20.5, h - 20.5, 20.5, 20.5))
        paintOver()
    }
    override func paintOver() {
        for (view, id) in [(web as NSView, "page"), (address, "address")] {
            let area = hits.last { $0.0 == id }?.1 ?? .zero
            if view.frame != area { view.frame = area }
        }
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        switch id {
        case "left": web.goBack()
        case "right": web.goForward()
        case "reload": if web.isLoading { web.stopLoading() } else { web.reload() }
        case "home": open(start)
        case "page", "address": break
        default: super.clicked(id, event)
        }
    }
    override func rightMouseDown(with event: NSEvent) {}

    func open(_ url: URL) { web.load(URLRequest(url: url)) }
    var isBlank: Bool { web.url == nil && !web.isLoading }
    @objc private func go() {
        let text = address.stringValue.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        window?.makeFirstResponder(web)
        if let url = URL(string: text), url.scheme == "http" || url.scheme == "https" {
            open(url)
        } else if !text.contains(" "), text.contains("."), let url = URL(string: "https://" + text) {
            open(url)
        } else {
            var search = URLComponents(string: "https://duckduckgo.com/")!
            search.queryItems = [URLQueryItem(name: "q", value: text)]
            if let url = search.url { open(url) }
        }
    }
    private func follow() {
        if window?.firstResponder !== address.currentEditor() { address.stringValue = web.url?.absoluteString ?? "" }
        needsDisplay = true
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { follow() }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { follow() }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { follow() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { follow() }
    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        follow()
        if (error as NSError).code != NSURLErrorCancelled { app.flash(error.localizedDescription, seconds: 4) }
    }
    // A link to a song, a station or a playlist goes to the player, and only when it was clicked.
    func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else {
            decisionHandler(.cancel)
            return
        }
        let music = Playlist.sound + Playlist.modules + Playlist.midi + ["m3u", "m3u8", "pls", "xspf"]
        if action.navigationType == .linkActivated, ["http", "https"].contains(scheme),
            music.contains(url.pathExtension.lowercased())
        {
            decisionHandler(.cancel)
            app.enter(url.absoluteString)
            return
        }
        decisionHandler(["http", "https", "about", "blob", "data"].contains(scheme) ? .allow : .cancel)
    }
}

extension App {
    func toggleBrowser() {
        if browser.isVisible {
            browser.orderOut(nil)
            return
        }
        if browser.contentView !== pages {
            browser.contentView = pages
            browser.setFrameTopLeftPoint(P(x: main.frame.maxX + 12, y: main.frame.maxY))
        }
        if pages.isBlank { pages.open(BrowserView.home) }
        browser.makeKeyAndOrderFront(nil)
    }
}
