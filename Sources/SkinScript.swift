import AppKit
import JavaScriptCore

// A skin's script runs in a bare JavaScript engine. It has no files, network, windows or
// timers of its own. It sees what is playing, moves the skin's parts and draws canvases.
final class SkinScript {
    // Stop a script that never returns. JavaScriptCore has this call but no public header for it.
    private typealias Limit =
        @convention(c) (
            JSContextGroupRef, Double,
            (@convention(c) (JSContextRef?, UnsafeMutableRawPointer?) -> Bool)?, UnsafeMutableRawPointer?
        ) -> Void
    private static let limit: Limit? = dlsym(
        UnsafeMutableRawPointer(bitPattern: -2), "JSContextGroupSetExecutionTimeLimit"
    ).map { unsafeBitCast($0, to: Limit.self) }
    private static let actions: Set<String> = [
        "previous", "play", "pause", "stop", "next", "back", "forward", "shuffle", "repeat", "mute",
        "playlist", "library", "video", "drawer", "shade", "eq", "autoEQ", "time", "visualization",
    ]

    let theme: SkinTheme
    private let context: JSContext
    private(set) var changes = [SkinWindow: [String: SkinChange]]()
    private(set) var version = 0
    private(set) var problem: String?
    private var drawings = [String: (text: String, steps: [[Any]])]()
    private var failures = 0
    private var last = Date.distantPast
    private var began = Date()
    private var running = true
    private var responding = false

    init?(_ theme: SkinTheme) {
        guard let text = theme.script, let context = JSContext(), let limit = Self.limit else { return nil }
        self.theme = theme
        self.context = context
        limit(JSContextGetGroup(context.jsGlobalContextRef), 0.25, { _, _ in true }, nil)
        context.exceptionHandler = { [weak self] _, error in self?.failed(error) }
        let act: @convention(block) (String, JSValue) -> Void = { [weak self] name, value in
            self?.act(name, value)
        }
        context.setObject(act, forKeyedSubscript: "__act" as NSString)
        context.setObject(
            { app.prefs.queue.tracks.prefix(2000).map(\.title) } as @convention(block) () -> [String],
            forKeyedSubscript: "__tracks" as NSString)
        context.evaluateScript(Self.prelude)
        update()
        context.evaluateScript(text, withSourceURL: URL(string: "skin.js"))
        fire("start")
    }

    private func failed(_ error: JSValue?) {
        let line = error?.objectForKeyedSubscript("line")?.toInt32() ?? 0
        report(error?.toString() ?? "stopped", line: Int(line))
    }
    private func report(_ text: String, line: Int = 0) {
        if problem == nil {
            let problem = "Script" + (line > 0 ? " line \(line)" : "") + ": " + text
            self.problem = problem
            if SkinPreview.isRequested {
                print("Warning: " + problem)
            } else {
                app.flash("Skin " + problem, seconds: 8)
            }
        }
        failures += 1
        if text.contains("terminated") || failures > 20 { running = false }
    }

    private func update() {
        let meter = app.spectrum
        let state: [String: Any] = [
            "status": ["playing", "paused", "stopped", "loading"].first {
                app.skinCondition($0, in: app.player)
            } ?? "stopped",
            "title": app.artistAndTitle.1, "artist": app.artistAndTitle.0, "song": app.current?.title ?? "",
            "position": app.elapsed, "duration": app.duration, "volume": app.prefs.volume,
            "balance": app.prefs.balance, "muted": app.prefs.muted, "shuffle": app.prefs.queue.shuffle,
            "repeat": app.prefs.queue.loop, "eq": app.prefs.eq, "gains": app.prefs.gains,
            "index": app.prefs.queue.index, "count": app.prefs.queue.tracks.count,
            "levels": meter.levels, "peaks": meter.peaks, "wave": meter.wave,
            "bass": app.skinValue("bass"), "mid": app.skinValue("mid"), "treble": app.skinValue("treble"),
            "level": app.skinValue("level"),
        ]
        context.objectForKeyedSubscript("__state")?.call(withArguments: [state])
    }

    // Only a click or key press lets a script do what the matching button does.
    func fire(_ event: String, _ name: String = "") {
        guard running else { return }
        responding = event == "click"
        context.objectForKeyedSubscript("__fire")?.call(withArguments: [event, name])
        responding = false
    }

    func tick(_ views: [Surface]) {
        guard running, -last.timeIntervalSinceNow > 0.03 else { return }
        last = Date()
        update()
        let time = -began.timeIntervalSinceNow
        context.objectForKeyedSubscript("__tick")?.call(withArguments: [time])
        for view in views {
            for part in view.skinLayout?.parts ?? [] where part.family == "canvas" {
                let old = drawings[part.name]?.text
                render(part.name, part.frame.size, time)
                if drawings[part.name]?.text != old {
                    view.setNeedsDisplay(part.frame.insetBy(dx: -1, dy: -1))
                }
            }
        }
    }
    private func render(_ name: String, _ size: NSSize, _ time: Double) {
        guard running,
            let text = context.objectForKeyedSubscript("__draw")?.call(
                withArguments: [name, size.width, size.height, time])?.toString(), text != "undefined"
        else { return }
        if drawings[name]?.text == text { return }
        let steps = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [[Any]] ?? []
        drawings[name] = (text, steps)
    }

    private func act(_ name: String, _ value: JSValue) {
        switch name {
        case "do":
            let action = value.toString() ?? ""
            guard Self.actions.contains(action) || (responding && SkinLayout.actions[action] != nil) else {
                report("\"\(action)\" only works while answering a click")
                return
            }
            RunLoop.main.perform { app.skinAction(action, from: app.player) }
        case "seek": if app.duration > 0 { app.seek(min(app.duration, max(0, value.toDouble()))) }
        case "volume": app.changeVolume(Int(min(100, max(0, value.toDouble()))))
        case "balance": app.player.setBalance(value.toDouble())
        case "gain":
            let index = Int(value.atIndex(0).toInt32())
            if (0...10).contains(index) { app.player.setGain(index, value.atIndex(1).toDouble()) }
        case "track":
            let index = Int(value.toInt32())
            if app.prefs.queue.tracks.indices.contains(index) { app.playAt(index) }
        case "message": app.flash(String((value.toString() ?? "").prefix(200)))
        case "sound": app.playSound(value.toString() ?? "")
        case "log": print("Script: " + (value.toString() ?? ""))
        case "part":
            guard let window = SkinWindow(rawValue: value.atIndex(0).toString() ?? ""),
                let part = value.atIndex(1).toString(), let options = value.atIndex(2)
            else { return }
            var change = changes[window]?[part] ?? SkinChange()
            func number(_ key: String) -> CGFloat? {
                guard let item = options.objectForKeyedSubscript(key), item.isNumber else { return nil }
                let number = item.toDouble()
                return number.isFinite ? CGFloat(min(100_000, max(-100_000, number))) : nil
            }
            if let item = options.objectForKeyedSubscript("visible"), item.isBoolean {
                change.visible = item.toBool()
            }
            if let item = options.objectForKeyedSubscript("text"), !item.isUndefined {
                change.text = String((item.toString() ?? "").prefix(1000))
            }
            change.x = number("x") ?? change.x
            change.y = number("y") ?? change.y
            change.width = number("width").map { max(1, $0) } ?? change.width
            change.height = number("height").map { max(1, $0) } ?? change.height
            change.opacity = number("opacity").map { min(1, max(0, $0)) } ?? change.opacity
            change.turn = number("turn") ?? change.turn
            change.frame = number("frame").map { Int($0) } ?? change.frame
            guard changes[window]?[part] != change else { return }
            changes[window, default: [:]][part] = change
            version += 1
            for view in [app.player, app.playlist, app.library, app.video.contentView as? Surface]
            where view?.skinWindow == window { view?.needsDisplay = true }
        default: break
        }
    }

    func paint(_ name: String, in rect: R) {
        if SkinPreview.isRequested {
            update()
            render(name, rect.size, 1)
        }
        guard let steps = drawings[name]?.steps, let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.clip(to: rect)
        cg.translateBy(x: rect.minX, y: rect.minY)
        var ink = NSColor.white
        var ramp: (NSGradient, P, P)?
        var width: CGFloat = 1
        var depth = 0
        func paint(_ path: NSBezierPath) {
            guard let (colors, a, b) = ramp else {
                path.paint(ink)
                return
            }
            path.clipped {
                colors.draw(
                    from: a, to: b, options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
            }
        }
        for step in steps {
            guard let kind = step.first as? String else { continue }
            let n = step.dropFirst().map { CGFloat(($0 as? Double) ?? 0) }
            func has(_ count: Int) -> Bool { n.count >= count && n.allSatisfy(\.isFinite) }
            func color(_ index: Int) -> NSColor? {
                (step[index] as? String).flatMap(SkinFile.color).map { NSColor(srgb: $0) }
            }
            switch kind {
            case "color" where step.count > 2:
                ink = (color(1) ?? .white).withAlphaComponent(min(1, max(0, n[1])))
                ramp = nil
            case "gradient" where step.count > 5:
                let colors = (step[1] as? [String] ?? []).compactMap(SkinFile.color).map { NSColor(srgb: $0) }
                if colors.count > 1, let gradient = NSGradient(colors: colors) {
                    ramp = (gradient, P(x: n[1], y: n[2]), P(x: n[3], y: n[4]))
                }
            case "width" where has(1): width = max(0.1, n[0])
            case "rect" where has(4): paint(NSBezierPath(rect: R(n[0], n[1], n[2], n[3])))
            case "box" where has(4): NSBezierPath(rect: R(n[0], n[1], n[2], n[3])).edge(ink, width)
            case "circle" where has(3):
                paint(NSBezierPath(ovalIn: R(n[0] - n[2], n[1] - n[2], 2 * n[2], 2 * n[2])))
            case "ring" where has(3):
                NSBezierPath(ovalIn: R(n[0] - n[2], n[1] - n[2], 2 * n[2], 2 * n[2])).edge(ink, width)
            case "line" where has(4): line(n[0], n[1], n[2], n[3], ink, width)
            case "path" where step.count > 3:
                let points = (step[1] as? [Double] ?? []).map { CGFloat($0) }
                guard points.count >= 4 else { continue }
                let path = NSBezierPath()
                path.lineJoinStyle = .round
                path.move(to: P(x: points[0], y: points[1]))
                for i in stride(from: 2, to: points.count - 1, by: 2) {
                    path.line(to: P(x: points[i], y: points[i + 1]))
                }
                if n[1] != 0 { path.close() }
                if n[2] != 0 { paint(path) } else { path.edge(ink, width) }
            case "text" where step.count > 5:
                let font = SkinTheme.current.font(.text, max(1, n[3])) ?? .systemFont(ofSize: max(1, n[3]))
                let text = NSAttributedString(
                    string: String((step[1] as? String ?? "").prefix(500)),
                    attributes: [.font: font, .foregroundColor: ink])
                text.draw(at: P(x: n[1] - text.size().width * n[4], y: n[2]))
            case "image" where step.count > 5:
                let art = SkinTheme.current.art[step[1] as? String ?? ""]
                art?.draw(in: R(n[1], n[2], max(1, n[3]), max(1, n[4])))
            case "blend": cg.setBlendMode(n.first == 1 ? .plusLighter : .normal)
            case "alpha" where has(1): cg.setAlpha(min(1, max(0, n[0])))
            case "push" where depth < 100:
                cg.saveGState()
                depth += 1
            case "pop" where depth > 0:
                cg.restoreGState()
                depth -= 1
            case "move" where has(2): cg.translateBy(x: n[0], y: n[1])
            case "turn" where has(1): cg.rotate(by: n[0] * .pi / 180)
            case "zoom" where has(2): cg.scaleBy(x: n[0], y: n[1])
            default: break
            }
        }
        while depth > 0 {
            cg.restoreGState()
            depth -= 1
        }
    }

    private static let prelude = """
        (() => {
          const act = __act, tracks = __tracks;
          delete globalThis.__act; delete globalThis.__tracks;
          const state = {}, handlers = [], timers = new Map(), canvases = {};
          let now = 0, ids = 0;
          const player = {};
          for (const key of ["status", "title", "artist", "song", "position", "duration", "volume", "balance",
            "muted", "shuffle", "repeat", "eq", "gains", "index", "count", "levels", "peaks", "wave", "bass",
            "mid", "treble", "level"])
            Object.defineProperty(player, key, { get: () => state[key], enumerable: true });
          Object.assign(player, {
            do: name => act("do", name), seek: s => act("seek", s), setVolume: v => act("volume", v),
            setBalance: v => act("balance", v), setGain: (band, db) => act("gain", [band, db]),
            playTrack: i => act("track", i), message: text => act("message", String(text)),
            on(event, name, fn) {
              if (typeof name === "function") { fn = name; name = ""; }
              handlers.push({ event, name, fn });
            }
          });
          Object.defineProperty(player, "tracks", { get: () => tracks() });
          globalThis.player = player;
          globalThis.part = (name, win = "player") => {
            const set = options => { act("part", [win, name, options]); return self; };
            const self = {
              set, show: () => set({ visible: true }), hide: () => set({ visible: false }),
              move: (x, y) => set({ x, y }), resize: (width, height) => set({ width, height }),
              text: text => set({ text: String(text) }), opacity: opacity => set({ opacity }),
              turn: turn => set({ turn }), frame: frame => set({ frame })
            };
            return self;
          };
          globalThis.draw = (name, fn) => { canvases[name] = fn; };
          globalThis.after = (seconds, fn) => { timers.set(++ids, { at: now + seconds, fn }); return ids; };
          globalThis.every = (seconds, fn) => {
            seconds = Math.max(0.03, seconds);
            timers.set(++ids, { at: now + seconds, every: seconds, fn }); return ids;
          };
          globalThis.cancel = id => timers.delete(id);
          globalThis.sound = name => act("sound", name);
          globalThis.log = (...items) => act("log", items.map(i =>
            typeof i === "object" ? JSON.stringify(i) : String(i)).join(" "));
          globalThis.console = { log, warn: log, error: log };
          let steps = [];
          const add = (...step) => { if (steps.length < 20000) steps.push(step); return g; };
          const g = {
            color: (hex, alpha = 1) => add("color", hex, alpha),
            gradient: (colors, x1, y1, x2, y2) => add("gradient", colors, x1, y1, x2, y2),
            width: n => add("width", n), rect: (x, y, w, h) => add("rect", x, y, w, h),
            box: (x, y, w, h) => add("box", x, y, w, h), circle: (x, y, r) => add("circle", x, y, r),
            ring: (x, y, r) => add("ring", x, y, r), line: (a, b, c, d) => add("line", a, b, c, d),
            path: (points, { close = false, fill = false } = {}) =>
              add("path", points.flat(), close ? 1 : 0, fill ? 1 : 0),
            text: (text, x, y, size = 10, align = "left") =>
              add("text", String(text), x, y, size, align === "center" ? 0.5 : align === "right" ? 1 : 0),
            image: (name, x, y, w, h) => add("image", name, x, y, w, h),
            glow: on => add("blend", on === false ? 0 : 1), alpha: n => add("alpha", n),
            push: () => add("push"), pop: () => add("pop"), move: (x, y) => add("move", x, y),
            turn: d => add("turn", d), zoom: (x, y = x) => add("zoom", x, y)
          };
          const hide = (name, value) => Object.defineProperty(globalThis, name, { value });
          let song, status;
          const fire = (event, name) => {
            for (const h of handlers) if (h.event === event && (!h.name || h.name === name)) h.fn(name);
          };
          hide("__state", next => Object.assign(state, next));
          hide("__fire", fire);
          hide("__tick", time => {
            now = time;
            if (song !== state.song) { song = state.song; fire("track", song); }
            if (status !== state.status) { status = state.status; fire("status", status); }
            for (const [id, timer] of [...timers]) if (timer.at <= now) {
              if (timer.every) timer.at = now + timer.every; else timers.delete(id);
              timer.fn();
            }
            fire("tick", "");
          });
          hide("__draw", (name, w, h, time) => {
            if (!canvases[name]) return undefined;
            steps = [];
            canvases[name](g, w, h, time);
            return JSON.stringify(steps);
          });
        })();
        """
}
