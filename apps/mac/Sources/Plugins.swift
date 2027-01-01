import AVFoundation
import AppKit
import JavaScriptCore

struct PluginInfo: Decodable {
    var name: String
    var version: String?
    var author: String?
    var about: String?
    var hosts: [String]?
}

struct SoundEffect: Equatable {
    var reverb: Float = 0
    var delayTime = 0.0
    var delayFeedback: Float = 0
    var delayMix: Float = 0
    var distortion: Float = 0
    var isSilent: Bool { reverb == 0 && delayMix == 0 && distortion == 0 }

    init?(_ value: JSValue) {
        guard value.isObject else { return nil }
        func number(_ object: JSValue?, _ key: String, _ range: ClosedRange<Double>) -> Double {
            guard let found = object?.objectForKeyedSubscript(key), found.isNumber else { return 0 }
            let number = found.toDouble()
            return number.isFinite ? min(range.upperBound, max(range.lowerBound, number)) : 0
        }
        reverb = Float(number(value, "reverb", 0...100))
        distortion = Float(number(value, "distortion", 0...100))
        let delay = value.objectForKeyedSubscript("delay")
        delayTime = number(delay, "time", 0...2)
        delayFeedback = Float(number(delay, "feedback", 0...95))
        delayMix = Float(number(delay, "mix", 0...100))
    }
    static func strongest(_ all: [SoundEffect]) -> SoundEffect? {
        guard var result = all.first else { return nil }
        for other in all.dropFirst() {
            result.reverb = max(result.reverb, other.reverb)
            result.distortion = max(result.distortion, other.distortion)
            if other.delayMix > result.delayMix {
                (result.delayTime, result.delayFeedback, result.delayMix) = (other.delayTime, other.delayFeedback, other.delayMix)
            }
        }
        return result.isSilent ? nil : result
    }
}

// A plug-in is a folder with plugin.json and plugin.js. Its script runs in a bare JavaScript engine and reaches
// the player, and the web addresses its plugin.json names, only through the winamp object.
final class Plugin {
    let folder: URL
    let info: PluginInfo
    var id: String { folder.lastPathComponent }
    private(set) var items = [String]()
    private(set) var effect: SoundEffect?
    private var context: JSContext?
    private var failures = 0
    private var run = 0

    private typealias Limit =
        @convention(c) (
            JSContextGroupRef, Double,
            (@convention(c) (JSContextRef?, UnsafeMutableRawPointer?) -> Bool)?, UnsafeMutableRawPointer?
        ) -> Void
    // JavaScriptCore has this call but no public header for it.
    private static let limit: Limit? = dlsym(
        UnsafeMutableRawPointer(bitPattern: -2), "JSContextGroupSetExecutionTimeLimit"
    ).map { unsafeBitCast($0, to: Limit.self) }

    init?(_ folder: URL) {
        let file = folder.appendingPathComponent("plugin.json")
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 100_000,
            let data = try? Data(contentsOf: file), let info = try? JSONDecoder().decode(PluginInfo.self, from: data),
            !info.name.isEmpty
        else { return nil }
        self.folder = folder
        self.info = info
    }
    var isRunning: Bool { context != nil }

    func start() {
        stop()
        let file = folder.appendingPathComponent("plugin.js")
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 2_000_000,
            let text = try? String(contentsOf: file, encoding: .utf8), let context = JSContext(), let limit = Self.limit
        else {
            app.flash("Plug-in " + info.name + " has no readable plugin.js", seconds: 6)
            return
        }
        limit(JSContextGetGroup(context.jsGlobalContextRef), 0.25, { _, _ in true }, nil)
        context.exceptionHandler = { [weak self] _, error in self?.failed(error) }
        let ticket = run
        func expose<T>(_ name: String, _ block: T) { context.setObject(block, forKeyedSubscript: name as NSString) }
        expose("__do", { [weak self] name, value in self?.act(name, value) } as @convention(block) (String, JSValue) -> Void)
        expose("__menu", { [weak self] title in
            if let self, self.items.count < 40 { self.items.append(String(title.prefix(80))) }
        } as @convention(block) (String) -> Void)
        expose("__effect", { [weak self] value in
            self?.effect = SoundEffect(value)
            app.plugins.effectsChanged()
        } as @convention(block) (JSValue) -> Void)
        expose("__timer", { [weak self] id, delay in
            DispatchQueue.main.asyncAfter(deadline: .now() + min(86_400, max(0, delay / 1000))) {
                guard let self, self.run == ticket else { return }
                self.call("__timeout", [id])
            }
        } as @convention(block) (Int, Double) -> Void)
        expose("__get", { [weak self] key in self.flatMap { app.prefs.pluginData?[$0.id]?[key] } }
            as @convention(block) (String) -> String?)
        expose("__set", { [weak self] key, value in
            guard let self, key.count < 200, value.utf8.count < 200_000 else { return }
            var all = app.prefs.pluginData ?? [:]
            var mine = all[self.id] ?? [:]
            guard mine[key] != nil || mine.count < 200 else { return }
            mine[key] = value
            all[self.id] = mine
            app.prefs.pluginData = all
        } as @convention(block) (String, String) -> Void)
        expose("__ask", { [weak self] title, placeholder in
            self.flatMap { app.prompt($0.info.name + ": " + String(title.prefix(60)), placeholder: String(placeholder.prefix(80))) }
        } as @convention(block) (String, String) -> String?)
        expose("__fetch", { [weak self] address, options, done in
            self?.fetch(address, options, done, ticket)
        } as @convention(block) (String, JSValue, JSValue) -> Void)
        self.context = context
        context.evaluateScript(Self.prelude)
        update()
        context.evaluateScript(text, withSourceURL: URL(string: "plugin.js"))
        call("__fire", ["start", ""])
    }
    func stop() {
        run += 1
        context = nil
        items = []
        failures = 0
        if effect != nil {
            effect = nil
            app.plugins.effectsChanged()
        }
    }

    private func failed(_ error: JSValue?) {
        let line = error?.objectForKeyedSubscript("line")?.toInt32() ?? 0
        failures += 1
        if failures == 1 {
            app.flash("Plug-in \(info.name)" + (line > 0 ? " line \(line)" : "") + ": " + (error?.toString() ?? "stopped"), seconds: 8)
        }
        if failures > 20 { DispatchQueue.main.async { [weak self] in self?.stop() } }
    }
    private func update() {
        let playing = app.playingTrack ?? app.current
        let names = app.artistAndTitle
        let track: Any = playing.map {
            [
                "title": names.1, "artist": names.0, "name": $0.title, "album": $0.album ?? "", "url": $0.location,
                "duration": app.duration,
            ] as [String: Any]
        } ?? NSNull()
        let status = [Playback.playing: "playing", .paused: "paused", .loading: "loading"][app.status] ?? "stopped"
        let state: [String: Any] = [
            "track": app.status == .stopped ? NSNull() : track, "status": status, "position": app.elapsed,
            "volume": app.prefs.volume, "station": app.onAir ?? "",
        ]
        context?.objectForKeyedSubscript("__state")?.call(withArguments: [state])
    }
    private func call(_ name: String, _ arguments: [Any]) {
        guard let context else { return }
        update()
        context.objectForKeyedSubscript(name)?.call(withArguments: arguments)
    }
    func fire(_ event: String, _ detail: String = "") { call("__fire", [event, detail]) }
    func choose(_ item: Int) { call("__item", [item]) }

    private func act(_ name: String, _ value: JSValue) {
        let number = value.isNumber && value.toDouble().isFinite ? value.toDouble() : nil
        switch name {
        case "play": if app.status != .playing { app.playPause() }
        case "pause": if app.status == .playing { app.pause() }
        case "stop": app.stop()
        case "fadeStop": app.fadeStop()
        case "next": app.next(1)
        case "previous": app.next(-1)
        case "seek": if let number { app.seek(number) }
        case "volume": if let number { app.changeVolume(Int(min(100, max(0, number)))) }
        case "flash": app.flash(String(value.toString().prefix(120)), seconds: 3)
        case "enqueue":
            let text = String(value.toString().prefix(2000))
            if text.hasPrefix("https://") || text.hasPrefix("http://") { app.enter(text, enqueue: true) }
        default: break
        }
    }
    private func fetch(_ address: String, _ options: JSValue, _ done: JSValue, _ ticket: Int) {
        func answer(_ status: Int, _ text: String) {
            guard run == ticket, context != nil else { return }
            update()
            done.call(withArguments: [status, text])
        }
        let hosts = (info.hosts ?? []).map { $0.lowercased() }
        guard let url = URL(string: address), url.scheme == "https", let host = url.host?.lowercased(),
            hosts.contains(host)
        else {
            DispatchQueue.main.async { answer(0, "This address is not listed under hosts in plugin.json") }
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        if options.isObject {
            let method = options.objectForKeyedSubscript("method")
            if method?.isString == true { request.httpMethod = String(method!.toString().uppercased().prefix(8)) }
            let body = options.objectForKeyedSubscript("body")
            if body?.isString == true { request.httpBody = Data(body!.toString().utf8.prefix(1_000_000)) }
            let headers = options.objectForKeyedSubscript("headers")?.toDictionary() ?? [:]
            for (key, value) in headers.prefix(30) {
                if let key = key as? String, let value = value as? String { request.setValue(value, forHTTPHeaderField: key) }
            }
        }
        Task { @MainActor in
            do {
                let (data, response) = try await Download.run(
                    request, limit: 1_000_000,
                    follows: { $0.scheme == "https" && hosts.contains($0.host?.lowercased() ?? "") })
                answer(response.statusCode, String(decoding: data, as: UTF8.self))
            } catch { answer(0, error.localizedDescription) }
        }
    }

    private static let prelude = """
        const winamp = (() => {
          const handlers = {}, items = [], timers = {};
          let timer = 1;
          const act = name => value => __do(name, value === undefined ? null : value);
          const api = {
            on(event, handler) { (handlers[event] = handlers[event] || []).push(handler) },
            menu(title, handler) { items.push(handler); __menu(String(title)) },
            play: act("play"), pause: act("pause"), stop: act("stop"), fadeStop: act("fadeStop"),
            next: act("next"), previous: act("previous"),
            seek: seconds => __do("seek", Number(seconds)),
            setVolume: percent => __do("volume", Number(percent)),
            flash: text => __do("flash", String(text)),
            enqueue: address => __do("enqueue", String(address)),
            effect: settings => __effect(settings || null),
            ask: (title, placeholder) => __ask(String(title), String(placeholder || "")),
            fetch(address, options, done) {
              if (typeof options === "function") { done = options; options = {} }
              __fetch(String(address), options || {}, done || (() => {}));
            },
            setTimeout(handler, delay) { const id = timer++; timers[id] = handler; __timer(id, Number(delay) || 0); return id },
            clearTimeout(id) { delete timers[id] },
            store: {
              get(key) { const value = __get(String(key)); return value == null ? undefined : JSON.parse(value) },
              set(key, value) { __set(String(key), JSON.stringify(value === undefined ? null : value)) },
            },
          };
          globalThis.__state = state => Object.assign(api, state);
          globalThis.__fire = (event, detail) => { for (const handler of handlers[event] || []) handler(detail) };
          globalThis.__item = index => { if (items[index]) items[index]() };
          globalThis.__timeout = id => { const handler = timers[id]; delete timers[id]; if (handler) handler() };
          return api;
        })();
        """
}

final class PluginHost {
    private(set) var all = [Plugin]()
    private var lastTrack: String?
    private var lastStatus = Playback.stopped
    private var lastStation: String?
    private var lastSecond = 0.0
    private(set) var effect: SoundEffect?

    var folder: URL {
        let folder = app.settingsURL.deletingLastPathComponent().appendingPathComponent("Plugins", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path),
            let bundled = Bundle.main.url(forResource: "Plugins", withExtension: nil)
        {
            try? FileManager.default.copyItem(at: bundled, to: folder)
        }
        return folder
    }
    func isEnabled(_ plugin: Plugin) -> Bool { app.prefs.enabledPlugins?.contains(plugin.id) == true }
    func reload() {
        all.forEach { $0.stop() }
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        all = folders.filter { $0.pathExtension.lowercased() == "wampplugin" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .prefix(100).compactMap(Plugin.init)
        for plugin in all where isEnabled(plugin) { plugin.start() }
    }
    func toggle(_ id: String) {
        guard let plugin = all.first(where: { $0.id == id }) else { return }
        var enabled = app.prefs.enabledPlugins ?? []
        if isEnabled(plugin) {
            enabled.removeAll { $0 == id }
            app.prefs.enabledPlugins = enabled
            plugin.stop()
            return
        }
        let hosts = plugin.info.hosts ?? []
        let text = [
            [plugin.info.name, plugin.info.version].compactMap { $0 }.joined(separator: " ")
                + (plugin.info.author.map { " by " + $0 } ?? ""),
            plugin.info.about ?? "",
            "It can see what you play, control the player and add effects."
                + (hosts.isEmpty ? " It can’t reach the internet." : " It can talk to " + hosts.joined(separator: ", ") + "."),
        ].filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard app.confirm("Turn On Plug-in", String(text.prefix(900)), "Turn On") else { return }
        app.prefs.enabledPlugins = enabled + [id]
        plugin.start()
    }
    func choose(_ id: String, _ item: Int) { all.first { $0.id == id }?.choose(item) }

    func effectsChanged() {
        let wanted = SoundEffect.strongest(all.compactMap(\.effect))
        guard wanted != effect else { return }
        effect = wanted
        Deck.effect = wanted
        guard let deck = app.deck else { return }
        if !deck.apply(wanted), app.status == .playing || app.status == .paused, !deck.isLive {
            app.playAt(app.prefs.queue.index, keepOrder: true, from: app.elapsed)
        }
    }
    func tick() {
        let running = all.filter(\.isRunning)
        guard !running.isEmpty else { return }
        let track = app.status == .stopped ? nil : app.playingTrack?.location
        if track != lastTrack {
            lastTrack = track
            if track != nil { running.forEach { $0.fire("track") } }
        }
        if app.status != lastStatus, app.status != .loading {
            lastStatus = app.status
            let name = [Playback.playing: "play", .paused: "pause"][app.status] ?? "stop"
            running.forEach { $0.fire(name) }
        }
        if app.onAir != lastStation {
            lastStation = app.onAir
            if let title = app.onAir { running.forEach { $0.fire("station", title) } }
        }
        let now = CACurrentMediaTime()
        if now - lastSecond >= 1 {
            lastSecond = now
            running.forEach { $0.fire("tick") }
        }
    }
}
