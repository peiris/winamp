import AppKit

enum SkinWindow: String, CaseIterable {
    case player, windowshade, playlist, library, video, visualizer, dialog, notification
}

// What a skin's script changed about one part.
struct SkinChange: Equatable {
    var visible: Bool?
    var x, y, width, height: CGFloat?
    var opacity: CGFloat?
    var turn: CGFloat?
    var scale: CGFloat?
    var frame: Int?
    var text: String?
}

// Places a window's controls anywhere over its artwork. The transparent parts of that
// artwork shape the window.
struct SkinLayout {
    enum Style: String { case bars, wave, fan, dots, knob }
    enum Anchor { case low, middle, high, both }
    struct Part {
        let name: String
        var frame: R
        var layer = 0.0
        var across = Anchor.low
        var down = Anchor.low
        var thumb: NSSize?
        var track: CGFloat?
        var row: CGFloat = 13.5
        var bar: CGFloat = 14
        var arrows = true
        var style: Style?
        var vertical = false
        var labels = false
        var color: Int?
        var when: [String] = []
        var on: [String] = []
        var action: String?
        var label: String?
        var text: String?
        var font: String?
        var size: CGFloat?
        var align: NSTextAlignment?
        var scroll = false
        var reverse = false
        var shader: String?
        var angle: CGFloat = 0
        var radius: CGFloat?
        var shape: String?
        var pivot: P?
        var motion = SkinMotion()
        var isMoving: Bool { motion.spin != 0 || motion.follow != nil }
        var change = SkinChange()
        var family: String { String(name.prefix { $0 != "." }) }
        var own: String { String(name.drop { $0 != "." }.dropFirst()) }
    }
    private(set) var size: NSSize
    private(set) var drawer: CGFloat = 0
    private(set) var wide = false
    private(set) var tall = false
    private(set) var least = NSSize.zero
    private(set) var most = NSSize(width: 4000, height: 4000)
    private(set) var parts: [Part] = []
    private(set) var names = Set<String>()
    private(set) var seconds = 4.0
    private(set) var corner = ["bottom", "right"]
    private(set) var slides = false

    static let controls = [
        "transport.previous": "previous", "transport.play": "play", "transport.pause": "pause",
        "transport.stop": "stop", "transport.playPause": "playPause", "transport.next": "next", "key.mute": "mute", "key.eq": "eq",
        "key.autoEQ": "autoEQ", "key.presets": "presets", "key.video": "video", "key.config": "config",
        "key.back": "back", "key.forward": "forward", "key.search": "search", "panelKey.repeat": "repeat",
        "panelKey.shuffle": "shuffle", "cap.open": "open", "cap.playlist": "pl", "cap.library": "ml",
        "windowKey.menu": "system", "windowKey.minimize": "minimize", "windowKey.shade": "shade",
        "windowKey.close": "quit", "logo": "about",
    ]
    // Footer buttons with the words and proportions they have in the standard windows.
    static let footers: [SkinWindow: [String: (id: String, title: String)]] = [
        .playlist: [
            "cap.add": ("Add", "Add"), "cap.remove": ("Rem", "Rem"), "cap.select": ("Sel", "Sel"),
            "cap.misc": ("Misc", "Misc"), "cap.manage": ("Manage", "Manage Playlist"),
        ],
        .library: [
            "cap.libraryMenu": ("libraryMenu", "Library"), "cap.play": ("playSelection", "Play"),
            "cap.enqueue": ("enqueue", "Enqueue"), "cap.bookmark": ("bookmark", "Bookmark"),
            "cap.remove": ("remove", "Remove"), "cap.filter": ("filter", "Filter…"),
        ],
        .video: [
            "cap.play": ("play", "Play"), "cap.normalVideo": ("normalVideo", "1×"),
            "cap.doubleVideo": ("doubleVideo", "2×"), "cap.external": ("external", "Open on YouTube"),
        ],
    ]
    static let displays = [
        "seek", "volume", "balance", "preamp", "equalizer", "curve", "spectrum", "title", "clock", "resize",
        "cover", "stars", "video", "visualizer",
    ]
    static let special: [SkinWindow: [String]] = [
        .player: ["list"], .playlist: ["list"], .library: ["list", "sidebar", "search"], .video: ["screen"],
    ]
    static let custom = ["picture", "button", "text", "canvas"]
    // Commands a skin's own buttons can run, by the names people see.
    static let actions = [
        "previous": "previous", "play": "play", "pause": "pause", "stop": "stop", "next": "next",
        "playPause": "playPause", "back": "back", "forward": "forward", "shuffle": "shuffle", "repeat": "repeat", "mute": "mute",
        "open": "open", "folder": "folder", "url": "url", "savePlaylist": "save", "loadPlaylist": "load",
        "playlist": "pl", "library": "ml", "video": "video", "drawer": "drawer", "shade": "shade",
        "minimize": "minimize", "close": "close", "quit": "quit", "menu": "system", "time": "time",
        "onTop": "top", "eq": "eq", "autoEQ": "autoEQ", "presets": "presets", "stopAfter": "after",
        "jump": "jump", "jumpTime": "jumpTime", "bookmark": "bookmarkCurrent", "info": "info",
        "about": "about", "search": "search", "searchAppleMusic": "searchAppleMusic",
        "lyrics": "lyrics", "lyricsEarlier": "lyricsEarlier", "lyricsLater": "lyricsLater", "visualization": "visual", "skins": "skins", "none": "none",
        "nextScene": "nextScene", "menuFile": "open:File", "menuPlay": "open:Play", "menuOptions": "open:Options",
        "menuView": "open:View", "menuHelp": "open:Help", "menuPlaylist": "open:Playlist",
        "menuSort": "open:Sort", "playlistAdd": "open:Add", "playlistRemove": "open:Rem",
        "playlistSelect": "open:Sel", "playlistMisc": "open:Misc", "playlistManage": "open:Manage",
    ]
    static let conditions: Set<String> = [
        "playing", "paused", "stopped", "loading", "stereo", "mono", "shuffle", "repeat", "repeatOne",
        "muted", "eq", "autoEQ", "drawer", "video", "playlist", "library", "remaining", "onTop", "active",
        "appleMusic", "hasVideo", "lyrics", "hasLyrics",
    ]
    private static let options: Set<String> = [
        "frame", "layer", "anchor", "thumb", "track", "row", "scrollbar", "arrows", "style", "vertical",
        "labels", "color", "when", "on", "action", "label", "text", "font", "size", "align", "scroll",
        "opacity", "reverse", "shader", "angle", "radius", "shape", "pivot", "spin", "follow", "turn", "move", "grow", "while",
    ]

    static func recognizes(_ name: String, in window: SkinWindow, row: Bool = false) -> Bool {
        if row && SkinRow.parts.contains(name) { return true }
        if row { return custom.contains(String(name.prefix { $0 != "." })) && recognizes(name, in: window) }
        if controls[name] != nil || displays.contains(name) { return true }
        if footers[window]?[name] != nil || special[window]?.contains(name) == true { return true }
        guard let dot = name.firstIndex(of: ".") else { return false }
        let own = name[name.index(after: dot)...]
        if name[..<dot] == "band" { return Int(own).map { (0...10).contains($0) } ?? false }
        return custom.contains(String(name[..<dot])) && SkinArt.isID(own)
    }

    init(_ value: Any, for window: SkinWindow, row: SkinRow.Kind? = nil, warnings: inout [String]) throws {
        let place = row.map { "rows." + $0.rawValue } ?? (window == .player ? "layout" : "windows." + window.rawValue)
        func wrong(_ text: String) -> SkinError { SkinError("skin.json: \(place) " + text) }
        guard let root = value as? [String: Any], let base = root["size"] as? [Double], base.count == 2,
            let zoom = root["scale"] == nil ? 1 : root["scale"] as? Double, (0.1...10).contains(zoom),
            (60...1600).contains(base[0] * zoom), (14...1200).contains(base[1] * zoom)
        else { throw wrong("needs a size from [60, 14] to [1600, 1200]") }
        for key in root.keys.sorted()
        where !["size", "scale", "parts", "drawer", "resize", "min", "max"].contains(key)
            && !(window == .notification && ["seconds", "corner", "enter"].contains(key))
        {
            warnings.append("\(place) has an unknown setting \"\(key)\"")
        }
        func pair(_ value: Any?) -> NSSize? {
            guard let list = value as? [Double], list.count == 2,
                list.allSatisfy({ $0 > 0 && $0 * zoom <= 10_000 })
            else { return nil }
            return NSSize(width: list[0] * zoom, height: list[1] * zoom)
        }
        size = NSSize(width: base[0] * zoom, height: base[1] * zoom)
        if let value = root["drawer"] {
            guard let height = value as? Double, window == .player, height > 0, height * zoom <= 800 else {
                throw wrong("needs drawer as a height, and only the player can have one")
            }
            drawer = height * zoom
        }
        if let value = root["seconds"] {
            guard let time = value as? Double, (1...30).contains(time) else { throw wrong("needs seconds from 1 to 30") }
            seconds = time
        }
        if let value = root["corner"] {
            let words = (value as? String ?? "").split(separator: " ").map(String.init)
            guard words.count == 2, ["top", "bottom"].contains(words[0]), ["left", "center", "right"].contains(words[1])
            else { throw wrong("needs a corner such as \"top right\"") }
            corner = words
        }
        if let value = root["enter"] {
            guard let way = value as? String, ["fade", "slide"].contains(way) else {
                throw wrong("needs enter to be \"fade\" or \"slide\"")
            }
            slides = way == "slide"
        }
        if let value = root["resize"] {
            guard let way = value as? String, ["both", "width", "height"].contains(way) else {
                throw wrong("needs resize to be \"both\", \"width\" or \"height\"")
            }
            wide = way != "height"
            tall = way != "width"
        }
        least = pair(root["min"]).map { NSSize(width: min(1600, $0.width), height: min(1200, $0.height)) } ?? size
        most = pair(root["max"]) ?? most
        let bounds = R(0, 0, size.width, size.height + drawer).insetBy(dx: -0.01, dy: -0.01)
        guard let entries = root["parts"] as? [String: Any] else { throw wrong("needs parts") }
        guard entries.count <= 800 else { throw wrong("can have up to 800 parts") }
        for (name, value) in entries {
            guard Self.recognizes(name, in: window, row: row != nil) else {
                warnings.append("\(place) part \"\(name)\" is not a known name")
                continue
            }
            names.insert(name)
            parts.append(
                try Self.part(
                    name, value, zoom: zoom, bounds: bounds, place: place, row: row != nil, warnings: &warnings))
        }
        parts.sort { ($0.layer, $0.name) < ($1.layer, $1.name) }
    }

    private static func part(
        _ name: String, _ value: Any, zoom: Double, bounds: R, place: String, row: Bool,
        warnings: inout [String]
    ) throws -> Part {
        let conditions = row ? Self.conditions.union(SkinRow.conditions) : Self.conditions
        func wrong(_ text: String) -> SkinError { SkinError("skin.json: \(place) part \"\(name)\" " + text) }
        let options = value as? [String: Any] ?? ["frame": value]
        guard let box = (options["frame"] as? [Double])?.map({ $0 * zoom }), box.count == 4,
            box[2] >= 1, box[3] >= 1, box[2] <= 3200, box[3] <= 3200, bounds.intersects(R(box[0], box[1], box[2], box[3]))
        else { throw wrong("needs [x, y, width, height] that touches the layout") }
        for option in options.keys.sorted() where !Self.options.contains(option) {
            warnings.append("\(place) part \"\(name)\" has an unknown option \"\(option)\"")
        }
        var part = Part(name: name, frame: R(box[0], box[1], box[2], box[3]))
        func number(_ key: String, _ range: ClosedRange<Double>) throws -> CGFloat? {
            guard let value = options[key] else { return nil }
            guard let number = value as? Double, range.contains(number) else {
                throw wrong("needs \(key) from \(range.lowerBound) to \(range.upperBound)")
            }
            return number
        }
        func list(_ key: String, _ known: Set<String>) throws -> [String] {
            guard let value = options[key] else { return [] }
            let words = value as? [String] ?? (value as? String).map { [$0] } ?? [""]
            for word in words where !known.contains(word.hasPrefix("!") ? String(word.dropFirst()) : word) {
                throw wrong("has an unknown condition \"\(word)\" in \(key)")
            }
            return words
        }
        part.layer = try number("layer", -100...100) ?? (part.family == "picture" ? -1 : 0)
        let words = Set((options["anchor"] as? String ?? "").split(separator: " ").map(String.init))
        for word in words where !["left", "right", "top", "bottom", "center"].contains(word) {
            throw wrong("has an unknown anchor \"\(word)\"")
        }
        func anchor(_ low: String, _ high: String) -> Anchor {
            if words.contains(low) { return words.contains(high) ? .both : .low }
            return words.contains(high) ? .high : words.contains("center") ? .middle : .low
        }
        part.across = anchor("left", "right")
        part.down = anchor("top", "bottom")
        if let value = options["thumb"] {
            guard let thumb = (value as? [Double])?.map({ $0 * zoom }), thumb.count == 2,
                thumb.allSatisfy({ (1...1600).contains($0) }),
                thumb[0] <= box[2] || options["vertical"] != nil || part.family == "band"
            else { throw wrong("needs thumb as [width, height]") }
            part.thumb = NSSize(width: thumb[0], height: thumb[1])
        }
        part.track = try number("track", 1...800).map { $0 * zoom }
        part.row = try number("row", 5...60).map { $0 * zoom } ?? part.row
        part.bar = try number("scrollbar", 0...40).map { $0 * zoom } ?? part.bar
        part.arrows = options["arrows"] as? Bool ?? true
        if let value = options["style"] {
            guard let style = (value as? String).flatMap(Style.init) else {
                throw wrong("needs style to be bars, wave, fan, dots or knob")
            }
            part.style = style
        }
        part.vertical = options["vertical"] as? Bool ?? false
        part.labels = options["labels"] as? Bool ?? false
        if let value = options["color"] {
            guard let color = SkinFile.color(value as? String ?? "") else {
                throw wrong("needs a color that looks like \"#1A2B3C\"")
            }
            part.color = color
        }
        part.when = try list("when", conditions)
        part.on = try list("on", conditions)
        if let value = options["action"] {
            guard let action = value as? String,
                actions[action] != nil || row && SkinRow.actions.contains(action)
            else {
                throw wrong("has an unknown action \"\(value)\"")
            }
            part.action = action
        }
        part.label = options["label"] as? String
        part.text = options["text"] as? String
        part.font = options["font"] as? String
        part.size = try number("size", 3...200).map { $0 * zoom }
        switch options["align"] as? String {
        case nil: break
        case "left": part.align = .left
        case "center": part.align = .center
        case "right": part.align = .right
        default: throw wrong("needs align to be left, center or right")
        }
        part.scroll = options["scroll"] as? Bool ?? false
        part.change.opacity = try number("opacity", 0...1)
        part.reverse = options["reverse"] as? Bool ?? false
        part.shader = options["shader"] as? String
        part.angle = try number("angle", -36_000...36_000) ?? 0
        part.radius = try number("radius", 0...1600).map { $0 * zoom }
        if let value = options["shape"] {
            guard let text = value as? String, text == "circle" || SkinShape.path(text) != nil else {
                throw wrong("needs shape to be \"circle\" or the d of an SVG path")
            }
            part.shape = text
        }
        func two(_ key: String) throws -> [CGFloat] {
            guard let value = options[key] else { return [] }
            guard let list = value as? [Double], list.count == 2, list.allSatisfy({ abs($0) <= 36_000 }) else {
                throw wrong("needs \(key) as two numbers")
            }
            return list.map { CGFloat($0) }
        }
        let pivot = try two("pivot")
        if pivot.count == 2 { part.pivot = P(x: pivot[0] * zoom, y: pivot[1] * zoom) }
        part.motion.spin = Double(try number("spin", -36_000...36_000) ?? 0)
        part.motion.turn = try two("turn")
        part.motion.move = try two("move").map { $0 * zoom }
        part.motion.grow = try two("grow")
        part.motion.playing = options["while"] as? String == "playing"
        if let value = options["follow"] {
            guard let name = value as? String, SkinMotion.values.contains(name) else {
                throw wrong("needs follow to be one of " + SkinMotion.values.joined(separator: ", "))
            }
            part.motion.follow = name
        }
        guard part.motion.follow != nil || part.motion.turn.isEmpty && part.motion.move.isEmpty && part.motion.grow.isEmpty
        else { throw wrong("needs follow for turn, move or grow") }
        return part
    }

    mutating func setRow(_ height: CGFloat) {
        for i in parts.indices where parts[i].name == "list" { parts[i].row = height }
    }
    func part(_ name: String) -> Part? {
        names.contains(name) ? parts.first { $0.name == name } : nil
    }
    func base(open: Bool) -> NSSize { NSSize(width: size.width, height: size.height + (open ? drawer : 0)) }
    func clamp(_ wanted: NSSize, open: Bool) -> NSSize {
        let base = base(open: open)
        let extra = base.height - size.height
        return NSSize(
            width: wide ? min(max(wanted.width, least.width), max(most.width, least.width)) : base.width,
            height: tall
                ? min(max(wanted.height, least.height + extra), max(most.height, least.height) + extra)
                : base.height)
    }

    // Moves and stretches every part to suit the window, and hides what the drawer covers.
    func fitted(to actual: NSSize, open: Bool, changes: [String: SkinChange]) -> SkinLayout {
        let base = base(open: open)
        let extra = NSSize(width: actual.width - base.width, height: actual.height - base.height)
        var result = self
        result.size = actual
        result.parts = parts.compactMap { part in
            if !open && part.frame.minY >= size.height { return nil }
            var part = part
            func shift(_ anchor: Anchor, _ low: inout CGFloat, _ length: inout CGFloat, _ extra: CGFloat) {
                switch anchor {
                case .low: break
                case .middle: low += extra / 2
                case .high: low += extra
                case .both: length = max(1, length + extra)
                }
            }
            shift(part.across, &part.frame.origin.x, &part.frame.size.width, extra.width)
            shift(part.down, &part.frame.origin.y, &part.frame.size.height, extra.height)
            if let change = changes[part.name] {
                if change.visible == false { return nil }
                part.frame = R(
                    change.x ?? part.frame.minX, change.y ?? part.frame.minY,
                    change.width ?? part.frame.width, change.height ?? part.frame.height)
                let opacity = change.opacity ?? part.change.opacity
                part.change = change
                part.change.opacity = opacity
                part.text = change.text ?? part.text
            }
            return part
        }
        return result
    }
}

extension SkinLayout.Part {
    var handle: NSSize {
        if let thumb { return thumb }
        if vertical { return NSSize(width: frame.width, height: min(17, frame.height)) }
        switch family {
        case "seek": return NSSize(width: min(33, frame.width), height: frame.height)
        case "preamp", "band": return NSSize(width: frame.width, height: min(18.8, frame.height))
        case "equalizer": return NSSize(width: min(9.3, frame.width / 10), height: min(18.8, frame.height))
        default: return NSSize(width: min(17, frame.width), height: frame.height)
        }
    }
    func column(_ i: Int) -> R {
        let width = frame.width / 10
        return R(frame.minX + CGFloat(i) * width, frame.minY, width, frame.height)
    }
    // Upright sliders are full at the top.
    func fraction(at p: P) -> CGFloat {
        let share =
            vertical
            ? 1 - (p.y - frame.minY - handle.height / 2) / max(1, frame.height - handle.height)
            : (p.x - frame.minX - handle.width / 2) / max(1, frame.width - handle.width)
        return min(1, max(0, reverse ? 1 - share : share))
    }
    // The share of a knob's range between two points around its center, positive when clockwise.
    func turn(from a: P, to b: P) -> CGFloat {
        let (ax, ay, bx, by) = (a.x - frame.midX, a.y - frame.midY, b.x - frame.midX, b.y - frame.midY)
        guard min(hypot(ax, ay), hypot(bx, by)) > frame.width * 0.1 else { return 0 }
        return atan2(ax * by - ay * bx, ax * bx + ay * by) / (1.5 * .pi)
    }
    func gain(at p: P) -> Double {
        let travel = max(1, frame.height - handle.height)
        return 12 - 24 * Double(min(1, max(0, (p.y - frame.minY - handle.height / 2) / travel)))
    }
    var page: Int { max(1, Int(frame.height / row)) }
}
