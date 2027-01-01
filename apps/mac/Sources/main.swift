import AVFoundation
import AppKit
import Carbon

AgentSkill.begin()
Lockdown.begin()
LyricSheet.matchIfRequested()
let application = NSApplication.shared
let app = App()
application.setActivationPolicy(SkinPreview.isRequested || SkinMaker.isRequested ? .prohibited : .regular)
application.delegate = app
application.run()

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    #if CHECKS
        let testing = CommandLine.arguments.contains("--test")
    #else
        let testing = false
    #endif
    var prefs = Settings()
    static let startWidth: CGFloat = 425
    let main = AmpWindow("Winamp", NSSize(width: startWidth, height: 197))
    let lib = AmpWindow("Media Library", NSSize(width: startWidth, height: 419))
    let list = AmpWindow("Playlist Editor", NSSize(width: startWidth, height: 318))
    let video = AmpWindow("Video", VideoView.normalSize)
    let browser = AmpWindow("Minibrowser", NSSize(width: 560, height: 420))
    lazy var pages = BrowserView(frame: R(0, 0, 560, 420))
    let plugins = PluginHost()
    let player = PlayerView(frame: .zero)
    let library = LibraryView(queue: false)
    let playlist = LibraryView(queue: true)
    let scope = ScopeView(frame: .zero)
    let pictures = VideoFeed()
    let visuals = VisualFeed()
    let music = YouTubeMusic()
    let offline = OfflineLibrary()
    let catalog = Catalog()
    let appleMusic = AppleMusic()
    let netease = NetEaseMusic()
    let notifier = Notifier()
    let lyrics = Lyrics()
    var fullscreen: FullscreenWindow?
    var videoWanted = false
    var measuredAt = 0.0
    var visualsBehindVideo = false
    private var visualSize: NSSize?
    private var videoSize: NSSize?
    var playingTrack: Track?
    var resolution: Task<Void, Never>?
    var preparing: Task<Void, Never>?
    var source: YouTubeMusic.PlaybackSource?
    var usingHLS = false
    var deck: Deck?
    var outgoing: Deck?
    var spectrum = Spectrum()
    var streamSamples: SampleWindow?
    var stream: AVPlayer?
    var streamEnd: NSObjectProtocol?
    var streamTitles: StreamTitles?
    var opening: MediaFile?
    var triedDecoders = false
    var passedOver = 0
    var renewedAt = Date.distantPast
    // What a radio or TV station says it is playing.
    var onAir: String?
    var status = Playback.stopped {
        didSet {
            guard oldValue != status else { return }
            player.needsDisplay = true
            redrawLayouts()
        }
    }
    var elapsed = 0.0, duration = 0.0
    var generation = 0
    var counted = false, stopAfter = false, restored = false
    var advancing: (delta: Int, automatic: Bool)?
    var message = "", messageUntil = Date.distantPast
    var grouped: [(AmpWindow, R)] = []
    var windows: [AmpWindow] { [main, lib, list, video] }
    var hotkeys: [EventHotKeyRef] = []
    let mediaKeys = MediaKeys()
    let updates = Updates()
    let popup = PlayerMenu()
    let skins = SkinLibrary()
    let inspector = SkinInspector()
    var monitor: Any?
    var pendingURLs: [URL] = []
    var ready = false
    var easyMove = true
    var script: SkinScript?
    var skinScene: Int?
    var visualTheme: SkinTheme?
    var playingTime = 0.0
    var refreshedAt = CACurrentMediaTime()
    var skinTrack: URL?
    let secondary = CommandLine.arguments.contains("--secondary")
    var isMinimized = false
    var fadeTimer: Timer?
    var ramping: Timer?
    var ripping: URL?
    var fadeLevel: Float = 1
    var seamless = false
    var displacedLibrary: (P, P)?
    var lastDisplayTime = Date.distantPast
    var lastIdleTitle: String?
    var hiddenWindows: [AmpWindow] = []
    var settingsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("winamp/Library.json")
    }
    private func moveOldFolder() {
        let folder = settingsURL.deletingLastPathComponent()
        let old = folder.deletingLastPathComponent().appendingPathComponent("WinAmp-mac")
        guard !FileManager.default.fileExists(atPath: folder.path) else { return }
        try? FileManager.default.moveItem(at: old, to: folder)
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        if SkinPreview.isRequested { exit(SkinPreview.run()) }
        if SkinMaker.isRequested { exit(SkinMaker.run()) }
        if !testing { moveOldFolder() }
        if !testing, let data = try? Data(contentsOf: settingsURL),
            let restored = try? JSONDecoder.saved.decode(Settings.self, from: data)
        {
            prefs = restored
            AudioOutput.chosen = prefs.outputDevice
            Deck.trimsSilence = prefs.trimSilence == true
            prefs.migratePlayerScale()
            prefs.migrateMainWindowTitle()
        } else {
            if let file = Bundle.main.url(forResource: "Bookmarks", withExtension: "json"),
                let data = try? Data(contentsOf: file)
            {
                prefs.bookmarks = (try? JSONDecoder().decode([Track].self, from: data)) ?? []
            }
            if !testing {
                var intro = Track(
                    URL(string: "https://www.youtube.com/watch?v=HaF-nRS_CWM")!,
                    title: "Winamp - It Really Whips the Llama's Ass")
                intro.duration = 6
                intro.video = true
                prefs.queue.tracks = [intro]
            }
        }
        Playlist.songs = Sound.songs
        offline.restore()
        catalog.load()
        if !testing { skins.watch() }
        let problem = skins.reload()
        main.contentView = player
        list.contentView = playlist
        lib.contentView = library
        video.contentView = scope
        for window in windows { window.delegate = self }
        position()
        var restoredWindows = Set<String>()
        for window in windows {
            if let string = prefs.frames[window.title] {
                let r = NSRectFromString(string)
                if NSScreen.screens.contains(where: { $0.visibleFrame.contains(P(x: r.midX, y: r.maxY - 8)) })
                {
                    window.setFrame(r, display: false)
                    restoredWindows.insert(window.title)
                }
            }
        }
        let previous = max(1, prefs.windowScale ?? 1)
        let legacy = prefs.windowScale == nil
        let restoreList = !legacy && restoredWindows.contains(list.title)
        let docked = !restoreList || isDockedBelow(list, main.frame)
        for win in [lib, video, list] {
            let factor = restoredWindows.contains(win.title) ? previous : 1
            let size = NSSize(width: win.frame.width / factor, height: win.frame.height / factor)
            if win === list {
                win.resize(restoreList ? size : NSSize(width: Self.startWidth, height: 318))
            } else {
                win.resizeToFit(size)
            }
        }
        let restoredWidth = restoredWindows.contains(main.title) ? main.frame.width / previous : Self.startWidth
        resizeMain(width: restoredWidth * prefs.scale)
        if docked {
            list.resize(NSSize(width: player.w, height: restoreList ? playlist.h : 318))
            list.setFrameTopLeftPoint(P(x: main.frame.minX, y: main.frame.minY))
        }
        lib.keepOnScreen()
        configureWindows()
        installMenus()
        if !testing { installHotKeys() }
        if !testing && !secondary {
            mediaKeys.connect()
            updates.start()
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [
            .keyDown, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .mouseMoved,
            .leftMouseDragged, .scrollWheel,
        ]) { event in
            if event.type != .keyDown {
                return self.popup.mouse(event) || self.inspector.handle(event) ? nil : event
            }
            if NSApp.modalWindow == nil, self.mediaKeys.functionKey(event) { return nil }
            if event.window === self.fullscreen { return event }
            if self.popup.key(event) || self.inspector.handle(event) { return nil }
            guard NSApp.modalWindow == nil, let win = event.window,
                self.windows.contains(where: { $0 === win }), !(win.firstResponder is NSTextView)
            else { return event }
            return self.key(event) ? nil : event
        }
        refresh()
        if !testing { AudioCD.watch { [weak self] in self?.refresh() } }
        if !testing { plugins.reload() }
        restorePlayback()
        if prefs.showLibrary { lib.orderFront(nil) }
        if prefs.showPlaylist {
            fitPlaylist()
            list.orderFront(nil)
        }
        main.makeKeyAndOrderFront(nil)
        ready = true
        if !pendingURLs.isEmpty {
            receive(pendingURLs, replace: true)
            pendingURLs = []
        }
        if let problem { flash("Skin: " + problem, seconds: 8) }
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { _ in
            self.tick()
            self.plugins.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in self.save() }
        #if CHECKS
            if testing {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.runChecks() }
            } else if CommandLine.arguments.contains("--netease") {
                checkNetEase()
            }
        #endif
    }
    func application(_ sender: NSApplication, open urls: [URL]) {
        if ready { receive(urls, replace: true) } else { pendingURLs += urls }
    }
    func applicationWillTerminate(_ notification: Notification) {
        save()
        mediaKeys.disconnect()
        stop()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if main.isMiniaturized { main.deminiaturize(nil) }
        main.makeKeyAndOrderFront(nil)
        return true
    }
    func windowWillMiniaturize(_ notification: Notification) {
        guard notification.object as? NSWindow === main else { return }
        unlinkWindows()
        hiddenWindows = windows.filter { $0 !== main && $0.isVisible }
        for window in hiddenWindows { window.orderOut(nil) }
        isMinimized = true
    }
    func windowDidDeminiaturize(_ notification: Notification) {
        for window in hiddenWindows { window.orderFront(nil) }
        hiddenWindows = []
        isMinimized = false
    }
    func windowDidBecomeKey(_ notification: Notification) { refresh() }
    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSWindow === lib { library.suggestions.dismiss(in: library) }
        if notification.object as? NSWindow === list { playlist.additions.dismiss(in: playlist) }
        refresh()
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        appleMusic.update()
        refresh()
    }
    func applicationDidResignActive(_ notification: Notification) {
        popup.close()
        refresh()
    }
    func save() {
        guard ready && !testing && !secondary else { return }
        prefs.windowScale = prefs.scale
        prefs.resume = status != .stopped && duration > 0 ? elapsed : nil
        for win in windows {
            let size = win.standardSize ?? win.logicalSize
            let frame = R(
                win.frame.minX, win.frame.maxY - size.height * prefs.scale, size.width * prefs.scale,
                size.height * prefs.scale)
            prefs.frames[win.title] = NSStringFromRect(frame)
        }
        if let height = playlist.expandedHeight {
            prefs.frames[list.title] = NSStringFromRect(
                R(
                    list.frame.minX, list.frame.maxY - height * prefs.scale, list.frame.width,
                    height * prefs.scale))
        }
        if let (_, moved) = displacedLibrary, lib.top == moved {
            prefs.frames[lib.title] = NSStringFromRect(
                R(lib.frame.minX, main.frame.minY - lib.frame.height, lib.frame.width, lib.frame.height))
        }
        rememberPosition()
        do {
            try FileManager.default.createDirectory(
                at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder.saved.encode(prefs)
            if (try? Data(contentsOf: settingsURL)) != data {
                try data.write(to: settingsURL, options: .atomic)
            }
            try catalog.save()
        } catch { flash("Save failed: " + error.localizedDescription) }
    }
    func refresh() {
        playlist.rebuild()
        library.rebuild()
        player.needsDisplay = true
    }
    func position() {
        unlinkWindows()
        let screen = NSScreen.main?.visibleFrame ?? R(0, 0, 1440, 900)
        let left = round(screen.midX - Self.startWidth * prefs.scale / 2)
        let top = min(screen.maxY, round(screen.midY + 312))
        main.setFrameTopLeftPoint(P(x: left, y: top))
        lib.setFrameTopLeftPoint(P(x: left, y: top - main.frame.height))
        list.setFrameTopLeftPoint(P(x: left, y: main.frame.minY))
        video.setFrameTopLeftPoint(P(x: main.frame.maxX, y: top))
        if list.isVisible { fitPlaylist() }
    }
    func configureWindows() {
        if !SkinTheme.all.indices.contains(prefs.theme) { prefs.theme = 0 }
        let theme = skins.open(prefs.theme)
        if playlist.expandedHeight != nil, theme !== SkinTheme.current { playlist.toggleShade() }
        SkinTheme.current = theme
        prefs.skin = SkinTheme.current.folder?.lastPathComponent
        for w in windows { w.level = prefs.onTop ? .floating : .normal }
        for view in [player, library, playlist, scope] as [Surface] {
            view.wantsLayer = true
            view.layerContentsRedrawPolicy = .duringViewResize
            view.needsDisplay = true
        }
        video.contentView?.needsDisplay = true
        library.styleSearchEditor()
        resizeMain()
        let group = attached
        let corner = main.frame.origin
        main.keepOnScreen()
        shift(group, x: main.frame.minX - corner.x, y: main.frame.minY - corner.y)
        for window in [lib, list, video] {
            let old = window.frame
            window.adoptSkin { window.resize($0) }
            if window.frame.size != old.size { window.keepOnScreen() }
        }
        library.needsLayout = true
        playlist.rebuild()
        library.rebuild()
        if script?.theme !== SkinTheme.current { script = SkinScript(SkinTheme.current) }
        adoptVisualizers()
    }
    func resizeLayout(_ view: Surface, _ size: NSSize) {
        if view === player {
            resizeMain(width: size.width * prefs.scale, height: size.height)
        } else {
            (view.window as? AmpWindow)?.resize(size)
            (view as? LibraryView)?.rebuild()
        }
    }
    func resizeMain(width: CGFloat? = nil, height: CGFloat? = nil) {
        unlinkWindows()
        let old = main.frame
        let scale = prefs.scale
        let docked = isDockedBelow(list, old)
        let sameWidth = abs(list.frame.width - old.width) < 2
        main.adoptSkin { size in
            let size = NSSize(width: width.map { $0 / scale } ?? size.width, height: height ?? size.height)
            let plain = player.skinPlan == nil
            main.resize(plain ? NSSize(width: max(Self.startWidth, size.width), height: player.bodyHeight) : size)
        }
        for win in [lib, video, list] where win.zoomFactor != scale {
            let size = win.preferredSize ?? win.logicalSize
            if win === list {
                win.resize(size)
            } else {
                win.resizeToFit(size)
                win.keepOnScreen()
            }
        }
        if docked {
            if sameWidth && playlist.skinPlan == nil {
                list.resize(NSSize(width: max(Self.startWidth, main.logicalSize.width), height: list.logicalSize.height))
            }
            list.setFrameTopLeftPoint(P(x: main.frame.minX, y: main.frame.minY))
        }
        playlist.rebuild()
        library.rebuild()
        if abs(lib.frame.maxY - old.minY) < 5 && displacedLibrary == nil {
            lib.setFrameTopLeftPoint(P(x: lib.frame.minX, y: main.frame.minY))
        }
        if !docked && abs(list.frame.minX - old.maxX) < 5 {
            list.setFrameTopLeftPoint(P(x: main.frame.maxX, y: list.frame.maxY))
        }
        if docked && list.isVisible { fitPlaylist() }
        player.needsDisplay = true
    }
    func isDockedBelow(_ child: AmpWindow, _ parent: R) -> Bool {
        abs(child.frame.maxY - parent.minY) < 5 && abs(child.frame.minX - parent.minX) < 5
    }
    func fitPlaylist() {
        unlinkWindows()
        if isDockedBelow(list, main.frame), let area = main.screen?.visibleFrame {
            let lift = min(max(0, area.minY - list.frame.minY), max(0, area.maxY - main.frame.maxY))
            if lift > 0 {
                main.setFrameOrigin(P(x: main.frame.minX, y: main.frame.minY + lift))
                list.setFrameTopLeftPoint(P(x: main.frame.minX, y: main.frame.minY))
            }
            if list.frame.minY < area.minY && playlist.expandedHeight == nil {
                let height = max(197, (main.frame.minY - area.minY) / prefs.scale)
                list.resize(
                    NSSize(
                        width: playlist.skinPlan == nil ? max(Self.startWidth, player.w) : list.logicalSize.width,
                        height: height))
            }
        } else {
            list.keepOnScreen()
        }
        if lib.isVisible && lib.frame.intersects(list.frame) && !lib.frame.intersects(main.frame) {
            lib.setFrameTopLeftPoint(P(x: main.frame.maxX, y: main.frame.maxY))
            lib.keepOnScreen()
        }
    }
    func beginDrag(_ win: NSWindow) {
        unlinkWindows()
        grouped = win === main ? attached.map { ($0, $0.frame) } : []
    }
    private var attached: [AmpWindow] {
        var cluster = [main]
        while let next = windows.first(where: { w in
            w.isVisible && !cluster.contains(w)
                && cluster.contains(where: { w.frame.intersects($0.frame.insetBy(dx: -6, dy: -6)) })
        }) {
            cluster.append(next)
        }
        return Array(cluster.dropFirst())
    }
    private func shift(_ group: [AmpWindow], x: CGFloat, y: CGFloat) {
        guard x != 0 || y != 0 else { return }
        for window in group { window.setFrameOrigin(P(x: window.frame.minX + x, y: window.frame.minY + y)) }
    }
    // With separate Spaces per display, macOS shows only part of a window that crosses two displays.
    private func gather(_ group: [AmpWindow]) {
        guard let screen = main.screen,
            NSScreen.screens.contains(where: { other in
                other != screen
                    && group.contains {
                        let overlap = $0.frame.intersection(other.frame)
                        return overlap.width > 1 && overlap.height > 1
                    }
            })
        else { return }
        let area = screen.visibleFrame
        let whole = group.reduce(main.frame) { $0.union($1.frame) }
        guard whole.width <= area.width, whole.height <= area.height else { return }
        unlinkWindows()
        shift(
            group, x: min(max(whole.minX, area.minX), area.maxX - whole.width) - whole.minX,
            y: min(max(whole.minY, area.minY), area.maxY - whole.height) - whole.minY)
    }
    // Mission Control and Spaces keep a window together with its child windows.
    // A child on a different display from its parent is not shown at all.
    func linkWindows() {
        guard NSEvent.pressedMouseButtons == 0, main.isVisible, !isMinimized else { return }
        gather([main] + attached)
        let wanted = attached.filter { $0.screen == main.screen }
        let linked = windows.filter { $0.parent === main }
        for window in linked where !wanted.contains(window) { main.removeChildWindow(window) }
        for window in wanted where !linked.contains(window) { main.addChildWindow(window, ordered: .above) }
    }
    // AppKit moves child windows with their parent, which would double the app's own moves.
    func unlinkWindows() {
        for window in windows where window.parent === main { main.removeChildWindow(window) }
    }
    func drag(_ win: NSWindow, to point: P) {
        var r = R(origin: point, size: win.frame.size)
        if !NSEvent.modifierFlags.contains(.shift) {
            for other in windows
            where win !== other && other.isVisible && !grouped.contains(where: { $0.0 === other }) {
                let o = other.frame
                if abs(r.minX - o.minX) < 9 { r.origin.x = o.minX }
                if abs(r.minX - o.maxX) < 9 { r.origin.x = o.maxX }
                if abs(r.maxX - o.minX) < 9 { r.origin.x = o.minX - r.width }
                if abs(r.maxY - o.maxY) < 9 { r.origin.y = o.maxY - r.height }
                if abs(r.maxY - o.minY) < 9 { r.origin.y = o.minY - r.height }
                if abs(r.minY - o.maxY) < 9 { r.origin.y = o.maxY }
            }
        }
        let displays = NSScreen.screens.filter { $0.frame.intersects(r) }
        let docking = win !== main && windows.contains {
            $0 !== win && $0.isVisible && $0.frame.intersects(r.insetBy(dx: -6, dy: -6))
        }
        if displays.count == 1 && !docking {
            r.origin.y = min(r.minY, displays[0].visibleFrame.maxY - r.height)
        }
        win.setFrameOrigin(r.origin)
        if let start = (win.contentView as? Surface)?.initial {
            for (other, old) in grouped {
                other.setFrameOrigin(P(x: old.minX + r.minX - start.minX, y: old.minY + r.minY - start.minY))
            }
        }
    }
    func snapped(_ size: NSSize, of win: NSWindow, from corner: P) -> NSSize {
        guard !NSEvent.modifierFlags.contains(.shift) else { return size }
        var (right, bottom) = (corner.x + size.width, corner.y - size.height)
        for other in windows where other !== win && other.isVisible {
            let o = other.frame
            for x in [o.minX, o.maxX] where abs(right - x) < 9 { right = x }
            for y in [o.minY, o.maxY] where abs(bottom - y) < 9 { bottom = y }
        }
        return NSSize(width: right - corner.x, height: corner.y - bottom)
    }
    // Videos and visualizations share a window, and each keeps its own size.
    private func fillVideo(_ view: Surface) {
        let isVideo = view is VideoView
        let isSwitch = isVideo != (video.contentView is VideoView)
        if isSwitch, (video.contentView as? Surface)?.skinPlan == nil {
            let size = video.preferredSize ?? video.logicalSize
            if isVideo { visualSize = size } else { videoSize = size }
        }
        video.contentView = view
        video.adoptSkin { video.resize($0) }
        guard isSwitch, view.skinPlan == nil else { return }
        let size = (isVideo ? videoSize : visualSize) ?? video.logicalSize
        let least = isVideo ? VideoView.leastSize : .zero
        video.resizeToFit(NSSize(width: max(least.width, size.width), height: max(least.height, size.height)))
    }
    func hideVideo() {
        unlinkWindows()
        video.orderOut(nil)
        if let container = video.contentView as? VideoView {
            container.detach()
            fillVideo(scope)
        }
        if let (old, moved) = displacedLibrary, lib.top == moved {
            lib.setFrameTopLeftPoint(P(x: old.x, y: main.frame.minY))
        }
        displacedLibrary = nil
    }
    func showVideo(movie: Bool = false) {
        unlinkWindows()
        pictures.release()
        if movie, let deck, let film = Movie(deck) {
            if !(video.contentView is VideoView), video.isVisible { visualsBehindVideo = true }
            (video.contentView as? VideoView)?.detach()
            let container = VideoView(frame: R(origin: .zero, size: video.logicalSize))
            fillVideo(container)
            container.show(film)
        } else if movie, usingHLS || source?.hls != nil {
            if !(video.contentView is VideoView), video.isVisible { visualsBehindVideo = true }
            let container = VideoView(frame: R(origin: .zero, size: video.logicalSize))
            fillVideo(container)
            if usingHLS {
                container.movie.player = stream
            } else if let hls = source?.hls {
                container.followAudio(from: hls, at: elapsed)
            }
        } else {
            visualsBehindVideo = false
            fillVideo(scope)
        }
        if video.frame.intersects(main.frame) || !video.isVisible {
            let screen = main.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
            let preferred = list.isVisible ? list.frame.maxX : main.frame.maxX
            let x = min(screen.maxX - video.frame.width, preferred)
            let top = max(screen.minY + video.frame.height, main.frame.maxY)
            video.setFrameTopLeftPoint(P(x: max(screen.minX, x), y: top))
            if lib.isVisible && lib.frame.intersects(video.frame) && abs(lib.frame.maxY - main.frame.minY) < 5
            {
                let old = lib.top
                let available = screen.maxY - screen.minY
                if available >= video.frame.height + lib.frame.height {
                    let lift = max(0, screen.minY + lib.frame.height - video.frame.minY)
                    if lift > 0 {
                        for w in [main, list, video] {
                            w.setFrameTopLeftPoint(P(x: w.frame.minX, y: w.frame.maxY + lift))
                        }
                    }
                    lib.setFrameTopLeftPoint(P(x: old.x, y: video.frame.minY))
                    displacedLibrary = (old, lib.top)
                }
            }
        }
        video.orderFront(nil)
    }
    func removeQueue(_ indexes: IndexSet) {
        let old = prefs.queue.index
        if indexes.contains(old) { stop() }
        let kept = IndexSet(prefs.queue.tracks.indices).subtracting(indexes)
        playlist.selected = IndexSet(
            kept.enumerated().filter { playlist.selected.contains($0.element) }.map(\.offset))
        for i in indexes.reversed() where prefs.queue.tracks.indices.contains(i) {
            prefs.queue.tracks.remove(at: i)
        }
        prefs.queue.select(
            min(max(0, old - indexes.count(in: 0..<old)), max(0, prefs.queue.tracks.count - 1)))
        refresh()
    }
    func reorder(_ from: Int, _ to: Int) {
        let playing = prefs.queue.index
        let item = prefs.queue.tracks.remove(at: from)
        prefs.queue.tracks.insert(item, at: to)
        prefs.queue.select(
            playing == from
                ? to
                : playing + (from > playing && to <= playing ? 1 : from < playing && to >= playing ? -1 : 0))
        refresh()
    }
    func installHotKeys() {
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                var key = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &key)
                let delta = key.id == 1 ? 5 : -5
                DispatchQueue.main.async { app.changeVolume(app.prefs.volume + delta) }
                return noErr
            }, 1,
            [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))],
            nil, nil)
        registerKeys()
    }
    func registerKeys() {
        for key in hotkeys { UnregisterEventHotKey(key) }
        hotkeys = []
        guard prefs.globalKeys && !testing && !secondary else { return }
        for (i, key) in [kVK_UpArrow, kVK_DownArrow].enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x5741_4d50, id: UInt32(i + 1))
            if RegisterEventHotKey(
                UInt32(key), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
                == noErr, let ref
            {
                hotkeys.append(ref)
            } else {
                flash("Global volume shortcut unavailable", seconds: 5)
            }
        }
    }
}
