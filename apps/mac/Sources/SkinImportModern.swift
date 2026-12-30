import AppKit

// Rebuilds what a modern Winamp skin describes in its XML: pictures, buttons, sliders, text and
// windows. Its compiled MAKI programs only run inside Winamp, so anything they do is left out.
final class ModernSkin {
    private struct Node {
        let name: String
        var values: [String: String]
        var children: [Node] = []
        subscript(_ key: String) -> String? { values[key] }
        func number(_ key: String) -> CGFloat? {
            values[key].flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }.flatMap {
                $0.isFinite ? CGFloat(min(100_000, max(-100_000, $0))) : nil
            }
        }
        func flag(_ key: String) -> Bool { values[key] == "1" || values[key]?.lowercased() == "true" }
    }
    // A place in the window at its first size, and which edges it follows when that changes.
    private struct Place {
        var frame: R
        var across = SkinLayout.Anchor.both
        var down = SkinLayout.Anchor.both
        var anchor: String {
            func words(_ anchor: SkinLayout.Anchor, _ low: String, _ high: String) -> [String] {
                switch anchor {
                case .low: [low]
                case .high: [high]
                case .both: [low, high]
                case .middle: ["center"]
                }
            }
            return (words(across, "left", "right") + words(down, "top", "bottom")).joined(separator: " ")
        }
    }

    private let archive: SkinArchive
    private let out: SkinBuilder
    private var files = [String: String]()
    private var root = ""
    private var bitmaps = [String: Node]()
    private var aliases = [String: String]()
    private var letters = [String: Node]()
    private var colors = [String: Node]()
    private var groups = [String: Node]()
    private var kinds = [String: String]()
    private var sheets = [String: CGImage]()
    private var cuts = [String: CGImage]()
    private var madeFonts = [String: String]()
    private var nodes = 0
    private var remaining = 16 << 20
    private var pixels = SkinBuilder.pixelLimit
    private var visits = 0
    private var hidden = Set<String>()
    private var sent = [String: [String: String]]()
    private var scoped = [String: [String: [String: String]]]()
    private var drawerTop: CGFloat = 0
    private var count = 0
    private var pictures: [(name: String, image: CGImage, frame: R, options: SkinBuilder.Options)] = []
    private var holes: [(CGImage, R)] = []
    private var containers: [Node] = []
    private var theme = [String: Node]()
    private var shown: [(CGImage, R)] = []
    private var covered: CGFloat = 0
    private var keepsDrawers = false
    private var attached = false
    private var clip: (CGImage, R)?
    private var addOn = false
    private(set) var scripts = 0
    private(set) var unlinked = 0

    init(_ archive: SkinArchive, to folder: URL) throws {
        self.archive = archive
        out = try SkinBuilder(folder, scale: 1)
        for name in archive.names where !name.hasPrefix("__MACOSX") { files[name.lowercased()] = name }
        guard
            let main = files.keys.filter({ $0 == "skin.xml" || $0.hasSuffix("/skin.xml") }).min(by: {
                $0.count < $1.count
            })
        else { throw SkinError("There is no skin.xml in this skin") }
        root = String(main.dropLast("skin.xml".count))
    }

    func convert(_ fallback: String) throws {
        let tree = try load(root + "skin.xml", level: 0, inside: [])
        var info = [String: String]()
        var themes: [Node] = []
        func collect(_ node: Node) {
            let id = (node["id"] ?? "").lowercased()
            switch node.name {
            case "bitmap" where bitmaps[id] == nil: bitmaps[id] = node
            case "elementalias": aliases[id] = node["target"]?.lowercased()
            case "bitmapfont", "truetypefont": letters[id] = node
            case "color": colors[id] = node
            case "groupdef":
                groups[id] = node
                if let tag = node["xuitag"]?.lowercased() { kinds[tag] = id }
            case "container":
                containers.append(node)
                node.children.forEach(collect)
                return
            case "gammaset": themes.append(node)
            case "script": scripts += 1
            case "name", "author": info[node.name] = info[node.name] ?? node["text"]
            default: break
            }
            node.children.forEach(collect)
        }
        tree.forEach(collect)
        func container(_ names: [String], _ guid: String) -> Node? {
            containers.first { names.contains(($0["id"] ?? "").lowercased()) }
                ?? containers.first { $0["component"]?.lowercased().contains(guid) == true }
        }
        for node in (themes.first { $0["id"]?.lowercased().contains("default") == true } ?? themes.first)?
            .children ?? []
        { theme[(node["id"] ?? "").lowercased()] = node }
        readColors()
        guard let main = container(["main"], "-") else {
            if addOn {
                throw SkinError(
                    "This skin is only artwork for ClassicPro, a Winamp add-on that holds its windows")
            }
            throw SkinError("This skin has no main window that can be carried over")
        }
        try build(.player, main, "normal")
        if out.parts[.player] != nil && !out.has("band.1", in: .player) {
            let others = containers.filter { $0["id"]?.lowercased() != "main" } + [main]
            let layouts = others.flatMap { box in
                box.children.filter {
                    $0.name == "layout"
                        && (box["id"]?.lowercased() != "main"
                            || !["normal", "shade"].contains(($0["id"] ?? "").lowercased()))
                }.map { (box, $0) }
            }
            let found = layouts.first { carries($0.1) { $0["action"]?.lowercased() == "eq_band" } }
            if let (box, layout) = found, let size = size(of: layout, in: box, least: 60),
                size.width < size.height * 5
            {
                try attach(layout, size)
            } else {
                try drawer()
            }
        }
        guard (out.parts[.player]?.count ?? 0) > 2 else {
            throw SkinError(
                "This skin builds its main window with compiled scripts, which only run in Winamp")
        }
        try build(.windowshade, main, "shade")
        for (window, names, guid, needed) in [
            (SkinWindow.playlist, ["pledit", "pl", "playlist"], "45f3f7c1", "list"),
            (.library, ["ml", "medialibrary", "library"], "6b0edf80", "list"),
            (.video, ["video", "myvideownd"], "f0816d7b", "screen"),
        ] {
            guard let node = container(names, guid) else { continue }
            try build(window, node, "normal")
            if !out.has(needed, in: window) { out.close(window) }
        }
        try out.finish(info["name"] ?? fallback, author: info["author"] ?? "")
    }

    private struct Tag {
        let range: Range<Int>
        let isEnd: Bool
        let name: String
        let values: [String: String]
        let isWhole: Bool
    }
    // Winamp accepts XML that is not well formed, so read it one tag at a time.
    private static func tag(_ text: [UInt8], at start: Int) -> Tag? {
        func isName(_ byte: UInt8) -> Bool {
            switch byte {
            case 48...58, 65...90, 95, 97...122, 45, 46, 128...: true
            default: false
            }
        }
        func string(_ range: Range<Int>) -> String { String(decoding: text[range], as: UTF8.self) }
        var at = start + 1
        let isEnd = at < text.count && text[at] == 47
        if isEnd { at += 1 }
        guard at < text.count, (65...90).contains(text[at]) || (97...122).contains(text[at]) else { return nil }
        let first = at
        while at < text.count, isName(text[at]) { at += 1 }
        let name = string(first..<at).lowercased()
        var values = [String: String]()
        var word: Range<Int>?
        var assigns = false
        let limit = min(text.count, start + 16_384)
        while at < limit {
            let byte = text[at]
            if byte == 62 {
                return Tag(range: start..<at + 1, isEnd: isEnd, name: name, values: values, isWhole: text[at - 1] == 47)
            }
            if byte == 34 || byte == 39 {
                guard let end = text[(at + 1)..<limit].firstIndex(of: byte) else { return nil }
                if assigns, let word { values[string(word).lowercased()] = string(at + 1..<end) }
                (word, assigns) = (nil, false)
                at = end + 1
            } else if isName(byte) {
                let begin = at
                while at < limit, isName(text[at]) { at += 1 }
                (word, assigns) = (begin..<at, false)
            } else {
                if byte == 61, word != nil, !assigns {
                    assigns = true
                } else if ![32, 9, 10, 13].contains(byte) {
                    (word, assigns) = (nil, false)
                }
                at += 1
            }
        }
        return nil
    }
    private static func withoutComments(_ data: Data) -> Data {
        var result = Data()
        var at = data.startIndex
        while let start = data.range(of: Data("<!--".utf8), in: at..<data.endIndex) {
            result += data[at..<start.lowerBound]
            at = data.range(of: Data("-->".utf8), in: start.upperBound..<data.endIndex)?.upperBound ?? data.endIndex
        }
        return result + data[at...]
    }
    private func load(_ path: String, level: Int, inside: Set<String>) throws -> [Node] {
        guard inside.count < 12, !inside.contains(path.lowercased()), let name = files[path.lowercased()] else {
            return []
        }
        let inside = inside.union([path.lowercased()])
        let data = Self.withoutComments(try archive.read(name, limit: min(remaining, 4 << 20)))
        remaining -= max(1000, data.count)
        guard remaining > 0 else { throw SkinError("The skin is too complex") }
        let text = Array((String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? "").utf8)
        let folder = path.contains("/") ? String(path[...path.lastIndex(of: "/")!]) : ""
        var stack = [Node(name: "", values: [:])]
        func close() {
            let node = stack.removeLast()
            stack[stack.count - 1].children.append(node)
        }
        var last = 0
        var at = 0
        var broken = 0
        while let start = text[at...].firstIndex(of: 60) {
            guard let tag = Self.tag(text, at: start) else {
                broken += 1
                guard broken < 5000 else { throw SkinError("The skin is too complex") }
                at = start + 1
                continue
            }
            at = tag.range.upperBound
            nodes += 1
            guard nodes < 200_000 else { throw SkinError("The skin is too complex") }
            if tag.isEnd {
                let words = String(decoding: text[last..<tag.range.lowerBound], as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let index = stack.lastIndex(where: { $0.name == tag.name }), index > 0 {
                    if !words.isEmpty && stack[index].children.isEmpty {
                        stack[index].values["text"] = stack[index].values["text"] ?? words
                    }
                    while stack.count > index { close() }
                }
                last = at
                continue
            }
            last = at
            if tag.name == "include" {
                if tag.values["file"]?.lowercased().contains("classicpro") == true { addOn = true }
                if let file = tag.values["file"], let found = find(file, from: folder) {
                    stack[stack.count - 1].children += try load(found, level: level + stack.count, inside: inside)
                }
                continue
            }
            while stack.count > 1, level + stack.count > 200 { close() }
            stack.append(Node(name: tag.name, values: tag.values))
            if tag.isWhole { close() }
        }
        while stack.count > 1 { close() }
        return stack[0].children
    }
    private func spend(_ width: CGFloat, _ height: CGFloat) -> Bool {
        let area = max(0, width) * max(0, height)
        guard area <= CGFloat(pixels) else { return false }
        pixels -= Int(area)
        return true
    }
    // Paths can use backslashes, any letter case, and the skin's own folder name.
    private func find(_ path: String, from folder: String) -> String? {
        guard path.utf8.count < 1000 else { return nil }
        var pieces = path.replacingOccurrences(of: "\\", with: "/").lowercased().split(separator: "/")
            .map(String.init).filter { $0 != "." }
        let direct = (root + pieces.joined(separator: "/")).lowercased()
        let near = (folder + pieces.joined(separator: "/")).lowercased()
        for candidate in [near, direct] where files[candidate] != nil { return candidate }
        while !pieces.isEmpty {
            pieces.removeFirst()
            let candidate = (root + pieces.joined(separator: "/")).lowercased()
            if files[candidate] != nil { return candidate }
        }
        return nil
    }

    private func image(_ name: String?) -> CGImage? {
        guard var id = name?.lowercased(), !id.isEmpty else { return nil }
        for _ in 0..<5 { id = aliases[id] ?? id }
        if let cut = cuts[id] { return cut }
        let node = bitmaps[id]
        guard let file = node?["file"] ?? (id.contains(".") ? id : nil), let found = find(file, from: root)
        else { return nil }
        if sheets[found] == nil {
            guard let sheet = (try? archive.read(files[found]!, limit: SkinFile.fileLimit)).flatMap(SkinBuilder.decode),
                spend(CGFloat(sheet.width), CGFloat(sheet.height))
            else { return nil }
            sheets[found] = sheet
        }
        guard let sheet = sheets[found] else { return nil }
        let x = node?.number("x") ?? 0
        let y = node?.number("y") ?? 0
        let area = R(
            x, y, node?.number("w") ?? CGFloat(sheet.width) - x,
            node?.number("h") ?? CGFloat(sheet.height) - y)
        cuts[id] = sheet.cropping(to: area).map { tinted($0, node?["gammagroup"]) }
        return cuts[id]
    }
    // A color theme gives each group of pictures its own gray, brightness and channel strength.
    private func tint(_ group: String?) -> (([Double]) -> [Double])? {
        guard let node = theme[(group ?? "").lowercased()] else { return nil }
        let values = (node["value"] ?? "").split(separator: ",").compactMap {
            Double($0.trimmingCharacters(in: .whitespaces))
        }
        guard values.count == 3 else { return nil }
        let gray = node.number("gray") ?? 0
        let boost = node.number("boost") ?? 0
        guard values != [0, 0, 0] || gray != 0 || boost != 0 else { return nil }
        let light: Double = boost == 1 ? 128 : boost == 2 ? 32 : 0
        let strength: Double = boost == 2 ? 4 : 1
        return { color in
            let one = gray == 1 ? color.max()! : color.reduce(0, +) / 3
            return (0..<3).map {
                min(255, max(0, ((gray == 0 ? color[$0] : one) + light) * strength * (1 + values[$0] / 4096)))
            }
        }
    }
    private func tinted(_ image: CGImage, _ group: String?) -> CGImage {
        let size = NSSize(width: image.width, height: image.height)
        guard let tint = tint(group), spend(size.width, size.height) else { return image }
        return SkinBuilder.compose(size) { context, draw in
            draw(image, R(origin: .zero, size: size))
            guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return }
            for y in 0..<context.height {
                for x in 0..<context.width {
                    let pixel = data + y * context.bytesPerRow + x * 4
                    let alpha = Double(pixel[3])
                    guard alpha > 0 else { continue }
                    let color = tint((0..<3).map { Double(pixel[$0]) * 255 / alpha })
                    for i in 0..<3 { pixel[i] = UInt8(color[i] * alpha / 255) }
                }
            }
        } ?? image
    }
    private func size(_ image: CGImage?) -> NSSize? {
        image.map { NSSize(width: $0.width, height: $0.height) }
    }
    private func color(_ text: String?, _ group: String? = nil) -> String? {
        guard let text else { return nil }
        let named = colors[text.lowercased()]
        let value = named?["value"] ?? text
        var numbers = value.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        if let hex = SkinFile.color(value) { numbers = [16, 8, 0].map { Int(hex >> $0 & 255) } }
        guard numbers.count >= 3 else { return nil }
        if let tint = tint(named?["gammagroup"] ?? group) {
            numbers = tint(numbers.prefix(3).map(Double.init)).map { Int($0) }
        }
        return SkinBuilder.hex(numbers)
    }
    private func readColors() {
        for (name, ids) in [
            "list": ["wasabi.list.background"], "listText": ["wasabi.list.text", "studio.list.text"],
            "listPlayingText": ["wasabi.list.text.current", "pledit.text.current"],
            "selection": [
                "wasabi.list.text.selected.background", "studio.list.item.selected",
                "wasabi.list.item.selected",
            ],
            "selectionText": [
                "wasabi.list.text.selected", "studio.list.item.selected.fg", "wasabi.list.item.selected.fg",
            ],
            "buttonText": ["wasabi.button.text"], "windowshadeText": ["font.display.songtickershade"],
        ] { out.colors[name] = ids.lazy.compactMap { self.colors[$0] == nil ? nil : self.color($0) }.first }
        if out.colors["list"] == nil, let text = out.colors["listText"] as? String {
            out.colors["list"] = SkinBuilder.contrast(text, "#000000") > 5 ? "#000000" : "#FFFFFF"
        }
        out.colors["display"] = out.colors["list"]
        out.colors["displayText"] = out.colors["listText"]
        let body = ["wasabi.frame.basetexture", "studio.basetexture", "player.main.bg", "player.main.center"]
        out.colors["case"] =
            body.lazy.compactMap { self.image($0) }.first.map(SkinBuilder.average) ?? "#8C95A8"
    }

    private func build(_ window: SkinWindow, _ container: Node, _ kind: String) throws {
        let layouts = container.children.filter { $0.name == "layout" }
        guard
            let layout = layouts.first(where: { $0["id"]?.lowercased() == kind })
                ?? (kind == "normal" ? layouts.first { $0["id"]?.lowercased() != "shade" } : nil)
        else { return }
        let back = backing(layout)
        let least = NSSize(width: layout.number("minimum_w") ?? 0, height: layout.number("minimum_h") ?? 0)
        guard let size = size(of: layout, in: container, least: 14) else { return }
        let width = size.width
        let height = size.height
        var options = SkinBuilder.Options()
        let wide =
            least.width > 0 && layout["maximum_w"] != layout["minimum_w"] || window != .player && back == nil
        let tall =
            window != .player && least.height > 0 && layout["maximum_h"] != layout["minimum_h"]
            && window != .windowshade
        if wide || tall {
            options["resize"] = wide && tall ? "both" : wide ? "width" : "height"
            options["min"] = [
                max(60, min(width, least.width)),
                max(14, window == .player ? 14 : min(height, least.height)),
            ]
        }
        out.open(window, size, options)
        if window == .player {
            keepsDrawers = !carries(layout, skips: { $0.name == "group" && Self.isDrawer($0) }, Self.plays)
        }
        try fill(window, layout, Place(frame: R(origin: .zero, size: size)))
        let framed = [.playlist, .library, .video].contains(window)
        if out.parts[window]?.isEmpty != false || framed && covered < width * height * 0.4 {
            out.close(window)
        }
    }
    private func size(of layout: Node, in container: Node, least: CGFloat) -> NSSize? {
        let back = size(backing(layout))
        func side(_ key: String, _ back: CGFloat?) -> CGFloat {
            let small = layout.number("minimum_" + key) ?? 0
            return layout.number(key) ?? layout.number("default_" + key)
                ?? max(small, back ?? container.number("default_" + key) ?? 0)
        }
        let size = NSSize(width: side("w", back?.width), height: side("h", back?.height))
        return (60...1600).contains(size.width) && (least...1200).contains(size.height) ? size : nil
    }
    private func backing(_ layout: Node) -> CGImage? {
        image(layout["alphabackground"]) ?? image(layout["background"])
    }
    private static func isDrawer(_ node: Node) -> Bool {
        node["id"]?.lowercased().contains("drawer") == true
    }
    private static func plays(_ node: Node) -> Bool { node["action"]?.lowercased() == "play" }
    private func carries(
        _ node: Node, skips: (Node) -> Bool = { _ in false }, _ test: (Node) -> Bool
    ) -> Bool {
        var seen = Set<String>()
        func search(_ node: Node, _ depth: Int) -> Bool {
            visits += 1
            if test(node) { return true }
            guard depth < 200, visits < 2_000_000, !skips(node) else { return false }
            let ids = [
                node.name == "group" ? node["id"]?.lowercased() : kinds[node.name], node["content"]?.lowercased(),
            ].compactMap { $0 }.filter { seen.insert($0).inserted }
            return node.children.contains { search($0, depth + 1) }
                || ids.contains { groups[$0].map { search($0, depth + 1) } ?? false }
        }
        return search(node, 0)
    }

    private func fill(_ window: SkinWindow, _ layout: Node, _ whole: Place) throws {
        covered = 0
        hidden = []
        sent = [:]
        scoped = [:]
        for node in layout.children {
            let targets = (node["target"] ?? "").lowercased().split(separator: ";").map(String.init)
            if node.name == "hideobject" { hidden.formUnion(targets) }
            if node.name == "sendparams" {
                for target in targets { sent[target, default: [:]].merge(node.values) { $1 } }
            }
        }
        try picture(window, backing(layout), whole, layout)
        // Some skins float their frame over the window as a second one that a script keeps in place.
        if let id = [SkinWindow.playlist: "pl", .library: "ml", .video: "vd"][window],
            let frame = containers.first(where: { $0["id"]?.lowercased() == "cont.clear." + id })?
                .children.first(where: { $0.name == "layout" })
        {
            try walk(frame.children, whole, window, depth: 0)
        }
        try walk(layout.children, whole, window, depth: 0)
        try finish(window)
    }
    // Skins with a separate equalizer window get it as the drawer, under the player.
    private func attach(_ layout: Node, _ size: NSSize) throws {
        let top = drawerTop
        out.resize(.player, height: top, drawer: size.height, width: max(limits(.player).width, size.width))
        try opener()
        attached = true
        defer { attached = false }
        try fill(.player, layout, Place(frame: R(0, top, size.width, size.height), across: .low, down: .low))
    }
    private func opener() throws {
        let opens = out.parts[.player]?.values.contains {
            ($0 as? SkinBuilder.Options)?["action"] as? String == "drawer"
        }
        guard opens != true else { return }
        out.place("key.config", in: .player, spot(NSSize(width: 26, height: 10)))
    }
    private func alpha(_ size: NSSize) -> ((CGFloat, CGFloat) -> UInt8)? {
        guard let image = SkinBuilder.compose(size, { _, draw in shown.forEach { draw($0.0, $0.1) } }),
            let data = image.dataProvider?.data as Data?
        else { return nil }
        return { x, y in
            guard x >= 0, y >= 0, Int(x) < image.width, Int(y) < image.height else { return 0 }
            return data[Int(y) * image.bytesPerRow + Int(x) * 4 + 3]
        }
    }
    // Many pictures end in empty space. The drawer belongs right under the part that shows.
    private func trim() {
        let size = limits(.player).size
        guard let alpha = alpha(size) else { return }
        let whole = Set(pictures.filter { $0.options.isEmpty || $0.options["tile"] != nil }.map(\.name))
        var low = (out.parts[.player] ?? [:]).reduce(CGFloat(20)) { low, part in
            guard !whole.contains(part.key), !part.key.hasPrefix("text."),
                let r = (part.value as? SkinBuilder.Options)?["frame"] as? [CGFloat]
            else { return low }
            return max(low, r[1] + r[3])
        }
        for y in stride(from: size.height - 1, to: low, by: -1)
        where stride(from: 0, to: size.width, by: 2).contains(where: { alpha($0, y) > 40 }) {
            low = y + 1
            break
        }
        guard low < drawerTop else { return }
        drawerTop = low
        for i in pictures.indices where whole.contains(pictures[i].name) {
            let r = pictures[i].frame
            guard r.maxY > low, r.minY < low - 1 else { continue }
            let image = pictures[i].image
            pictures[i].frame.size.height = low - r.minY
            if pictures[i].options.isEmpty {
                let height = CGFloat(image.height) * (low - r.minY) / r.height
                pictures[i].image =
                    image.cropping(to: R(0, 0, CGFloat(image.width), max(1, height.rounded()))) ?? image
            }
            out.move(pictures[i].name, in: .player, to: pictures[i].frame)
        }
    }
    // The lowest free place on the picture itself, since the window can have any shape.
    private func spot(_ size: NSSize) -> R {
        let area = limits(.player)
        let standard = R(max(0, area.width - 34), max(0, drawerTop - 12), size.width, size.height)
        guard let alpha = alpha(NSSize(width: area.width, height: drawerTop)) else { return standard }
        let taken = (out.parts[.player] ?? [:]).compactMap { name, value -> R? in
            guard !name.hasPrefix("picture."), let part = value as? SkinBuilder.Options,
                let r = part["frame"] as? [CGFloat]
            else { return nil }
            return R(r[0], r[1], r[2], r[3]).insetBy(dx: -2, dy: -2)
        }
        for free in [true, false] {
            for y in stride(from: drawerTop - size.height - 3, through: 0, by: -2) {
                for x in stride(from: area.width - size.width - 3, through: 0, by: -2) {
                    let r = R(x, y, size.width, size.height)
                    if free && taken.contains(where: { $0.intersects(r) }) { continue }
                    let solid = stride(from: 0, through: size.width, by: size.width / 4).allSatisfy { dx in
                        [0, size.height / 2, size.height - 1].allSatisfy { alpha(x + dx, y + $0) > 150 }
                    }
                    if solid { return r }
                }
            }
        }
        return standard
    }

    // Winamp cuts these shapes out of the window. Here they are cut out of the pictures.
    private func finish(_ window: SkinWindow) throws {
        for i in pictures.indices {
            var picture = pictures[i]
            defer { pictures[i] = picture }
            let r = picture.frame
            let hit = holes.filter { $0.1.intersects(r) }
            let tiled = picture.options["tile"] != nil && picture.options.count == 1
            if !hit.isEmpty && (picture.options.isEmpty || tiled) {
                let tile = NSSize(width: picture.image.width, height: picture.image.height)
                let size = tiled ? NSSize(width: ceil(r.width), height: ceil(r.height)) : tile
                guard spend(size.width, size.height),
                    size.width / tile.width * size.height / tile.height < 100_000
                else { continue }
                picture.options = [:]
                picture.image =
                    SkinBuilder.compose(size) { context, draw in
                        for x in stride(from: 0, to: size.width, by: tile.width) {
                            for y in stride(from: 0, to: size.height, by: tile.height) {
                                draw(picture.image, R(origin: P(x: x, y: y), size: tile))
                            }
                        }
                        context.setBlendMode(.destinationOut)
                        for (hole, area) in hit {
                            let x = size.width / r.width
                            let y = size.height / r.height
                            draw(
                                hole,
                                R(
                                    (area.minX - r.minX) * x, (area.minY - r.minY) * y, area.width * x,
                                    area.height * y))
                        }
                    } ?? picture.image
            }
            if window == .player { shown.append((picture.image, r)) }
        }
        if window == .player && !attached { trim() }
        for picture in pictures { try out.add(picture.name, picture.image, picture.options) }
        pictures = []
        holes = []
    }

    // A script slides the equalizer out in most of these skins, so give it a drawer that needs none.
    private func drawer() throws {
        let width = limits(.player).width
        guard width >= 200, let color = out.colors["case"] as? String else { return }
        let height: CGFloat = 110
        out.resize(.player, height: drawerTop, drawer: height, width: width)
        try opener()
        let fill = SkinBuilder.compose(NSSize(width: 4, height: 4)) { context, _ in
            context.setFillColor(NSColor(srgb: SkinFile.color(color)!).cgColor)
            context.fill(R(0, 0, 4, 4))
        }
        try out.add("picture.drawer", fill)
        let y = drawerTop
        out.place("picture.drawer", in: .player, R(4, y, width - 8, height), ["anchor": "left right"])
        for (i, name) in ["key.eq", "key.autoEQ", "key.presets"].enumerated() {
            out.place(name, in: .player, R(12, y + 12 + CGFloat(i) * 20, 52, 15))
        }
        out.place("preamp", in: .player, R(76, y + 8, 14, 84), ["thumb": [12, 16], "track": 9])
        out.place(
            "equalizer", in: .player, R(104, y + 8, width - 118, 84),
            ["thumb": [12, 16], "track": 9, "labels": true, "anchor": "left right"])
    }

    private func place(_ node: Node, in parent: Place, _ standard: NSSize?) -> Place {
        func fit(
            _ start: CGFloat, _ length: CGFloat, _ outer: SkinLayout.Anchor, _ position: CGFloat, _ end: Bool,
            _ size: CGFloat?, _ grows: Bool, _ standard: CGFloat?
        ) -> (CGFloat, CGFloat, SkinLayout.Anchor) {
            let offset = end ? length + position : position
            let extent = grows ? length + (size ?? 0) : size ?? standard ?? max(1, length - offset)
            let fills = grows || size == nil && standard == nil
            return (
                start + offset, extent,
                outer != .both ? outer : end ? .high : fills ? .both : .low
            )
        }
        let across = fit(
            parent.frame.minX, parent.frame.width, parent.across, node.number("x") ?? 0, node.flag("relatx"),
            node.number("w"), node.flag("relatw"), standard?.width)
        let down = fit(
            parent.frame.minY, parent.frame.height, parent.down, node.number("y") ?? 0, node.flag("relaty"),
            node.number("h"), node.flag("relath"), standard?.height)
        return Place(
            frame: R(across.0, down.0, max(1, across.1), max(1, down.1)), across: across.2, down: down.2)
    }

    private func walk(_ list: [Node], _ parent: Place, _ window: SkinWindow, depth: Int) throws {
        visits += list.count
        guard depth < 24, visits < 2_000_000 else { return }
        for original in list where count < 6000 {
            var node = original
            let id = (node["id"] ?? "").lowercased()
            if depth > 0 && hidden.contains(id) || node["visible"] == "0" {
                guard window == .player, keepsDrawers, carries(node, Self.plays) else { continue }
            }
            if window == .player && !keepsDrawers && node.name == "group" && Self.isDrawer(node) {
                try handle(id, node, parent, window)
                continue
            }
            if depth > 0, let values = sent[id] {
                node.values.merge(values.filter { $0.key != "target" }) { $1 }
            }
            if node.number("alpha") == 0 && node["image"] != nil { continue }
            if let region = node.number("sysregion"), region < 0 {
                if let shape = image(node["image"]) {
                    holes.append((shape, place(node, in: parent, size(shape)).frame))
                }
                continue
            }
            count += 1
            switch node.name {
            case "group":
                let before = Set(out.parts[window]?.keys.map { $0 } ?? [])
                try expand(id, node, parent, window, depth)
                // This drawer opens from behind the player. Its buttons have to be in reach.
                if window == .player && keepsDrawers && Self.isDrawer(node) {
                    out.raise(window) { $0.hasPrefix("button.") && !before.contains($0) }
                }
            case "layer":
                let picture = image(node["image"])
                try self.picture(window, picture, place(node, in: parent, size(picture)), node)
            case "animatedlayer": try animation(window, node, parent)
            case "button", "togglebutton", "nstatesbutton": try button(window, node, parent)
            case "slider": try slider(window, node, parent)
            case "status":
                for (key, state) in [
                    ("stopbitmap", "stopped"), ("playbitmap", "playing"), ("pausebitmap", "paused"),
                ] {
                    let picture = image(node[key])
                    try self.picture(
                        window, picture, place(node, in: parent, size(picture)), node, ["when": state])
                }
            case "text", "songticker": try text(window, node, parent)
            case "vis", "eqvis":
                // This one is only a shape that Winamp uses to cut the window.
                if node["sysregion"]?.lowercased() == "and" { continue }
                let name = node.name == "vis" ? "spectrum" : "curve"
                if name == "spectrum", out.colors["spectrum"] == nil {
                    let bands = (1...16).compactMap { color(node["colorband\($0)"]) }
                    if bands.count == 16 { out.colors["spectrum"] = Array(bands.reversed()) }
                }
                put(name, window, place(node, in: parent, nil), node)
            case "grid":
                let left = image(node["left"])
                let right = image(node["right"])
                let area = place(node, in: parent, nil)
                let a = size(left)?.width ?? 0
                let b = size(right)?.width ?? 0
                var middle = area
                middle.frame = R(
                    area.frame.minX + a, area.frame.minY, max(1, area.frame.width - a - b), area.frame.height)
                try picture(window, image(node["middle"]), middle, node)
                var low = area
                low.frame.size.width = max(1, a)
                if low.across == .both { low.across = .low }
                try picture(window, left, low, node)
                var high = area
                high.frame = R(area.frame.maxX - b, area.frame.minY, max(1, b), area.frame.height)
                if high.across == .both { high.across = .high }
                try picture(window, right, high, node)
            case "rect":
                guard let color = color(node["color"], node["gammagroup"]) else { continue }
                let area = place(node, in: parent, nil)
                let filled = node["filled"] == "1"
                let size = filled ? NSSize(width: 4, height: 4) : area.frame.integral.size
                guard spend(size.width, size.height) else { continue }
                let box = SkinBuilder.compose(size) { context, _ in
                    let ink = NSColor(srgb: SkinFile.color(color)!).cgColor
                    context.setFillColor(ink)
                    context.setStrokeColor(ink)
                    let r = R(origin: .zero, size: size)
                    if filled {
                        context.fill(r)
                    } else {
                        context.stroke(r.insetBy(dx: 0.5, dy: 0.5), width: 1)
                    }
                }
                try picture(window, box, area, node)
            case "menu":
                let word = (node["menu"] ?? "").lowercased().split { ":_".contains($0) }.last ?? ""
                let menus = [
                    "file": "menuFile", "play": "menuPlay", "options": "menuOptions", "windows": "menuView",
                    "view": "menuView", "help": "menuHelp", "playlist": "menuPlaylist", "sort": "menuSort",
                ]
                if let action = menus[String(word)] {
                    count += 1
                    put(
                        "button.\(action)\(count)", window, place(node, in: parent, nil), node,
                        ["action": action])
                }
            case "component", "windowholder": holder(window, place(node, in: parent, nil))
            default:
                if let id = kinds[node.name] { try expand(id, node, parent, window, depth) }
            }
        }
    }

    private func expand(_ id: String, _ node: Node, _ parent: Place, _ window: SkinWindow, _ depth: Int)
        throws
    {
        guard let group = groups[id],
            group["visible"] != "0" || node["visible"] == "1"
                || window == .player && keepsDrawers && carries(group, Self.plays)
        else { return }
        var frame = node
        for key in ["w", "h", "relatw", "relath", "x", "y", "relatx", "relaty"] where node[key] == nil {
            frame.values[key] = group[key]
        }
        let back = image(group["background"] ?? node["background"])
        let area = place(frame, in: parent, group["w"] == nil && group["h"] == nil ? size(back) : nil)
        let outer = sent
        let around = clip
        defer {
            sent = outer
            clip = around
        }
        if (group["drawbackground"] ?? node["drawbackground"]) == "0" {
            clip = back.map { ($0, area.frame) }
        } else {
            try picture(window, back, area, frame)
        }
        if let own = scoped[(node["instanceid"] ?? id).lowercased()] {
            for (target, values) in own { sent[target, default: [:]].merge(values) { $1 } }
        }
        let arranged = arrange(group, area, window)
        if let parent = group["inherit_group"]?.lowercased(), parent != id, let base = groups[parent] {
            try walk(base.children, area, window, depth: depth + 1)
        }
        try walk(arranged, area, window, depth: depth + 1)
        // Winamp's standard frame script puts the content group inside the frame.
        guard let content = node["content"]?.lowercased(),
            let script = group.children.first(where: {
                $0.name == "script" && $0["file"]?.lowercased().hasSuffix("standardframe.maki") == true
            })
        else { return }
        let numbers = (script["param"] ?? "").split(separator: ",").map(String.init)
        guard numbers.count >= 8 else { return }
        let inside = Node(
            name: "group",
            values: Dictionary(
                uniqueKeysWithValues: zip(
                    ["x", "y", "w", "h", "relatx", "relaty", "relatw", "relath"], numbers)))
        try expand(content, inside, area, window, depth + 1)
    }

    private func words(_ text: String, _ size: CGFloat) -> CGFloat {
        let font = NSFont(name: "ArialMT", size: size) ?? .systemFont(ofSize: size)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width) + 6
    }
    // Two of Winamp's own scripts only line things up, so their work can be done here.
    private func arrange(_ group: Node, _ area: Place, _ window: SkinWindow) -> [Node] {
        var list = group.children
        for node in list where node.name == "sendparams" {
            guard let name = node["group"]?.lowercased() else { continue }
            for target in (node["target"] ?? "").lowercased().split(separator: ";").map(String.init) {
                scoped[name, default: [:]][target, default: [:]].merge(
                    node.values.filter { !["group", "target"].contains($0.key) }
                ) { $1 }
            }
        }
        func script(_ name: String) -> Bool {
            list.contains { $0.name == "script" && $0["file"]?.lowercased().hasSuffix(name) == true }
        }
        if script("menualign.maki") {
            var x: CGFloat = 0
            for i in list.indices where list[i].name == "group" {
                guard let item = groups[(list[i]["id"] ?? "").lowercased()],
                    let source = item["autowidthsource"]?.lowercased(),
                    let label = item.children.first(where: { $0["id"]?.lowercased() == source }),
                    let width = size(image(label["image"]))?.width
                else { continue }
                list[i].values["x"] = "\(x)"
                list[i].values["w"] = "\(width)"
                x += width
            }
        }
        if script("titlebar.maki"),
            let i = list.firstIndex(where: { $0["id"]?.lowercased() == "window.titlebar.title" })
        {
            let given = sent["window.titlebar.title"]?["default"] ?? ""
            let title = given.isEmpty || given.hasPrefix(":") ? name(window) : given
            let width = words(title.uppercased(), (list[i].number("fontsize") ?? 11) * 0.8) + 6
            let start = max(0, ((area.frame.width - width) / 2).rounded())
            list[i].values["x"] = "\(start)"
            list[i].values["w"] = "\(width)"
            list[i].values["align"] = "center"
            list[i].values["text"] = title.uppercased()
            for j in list.indices where list[j].name == "group" {
                let side = (list[j]["instanceid"] ?? "").lowercased()
                if side.hasSuffix(".left") { list[j].values["w"] = "\(start - 4)" }
                if side.hasSuffix(".right") {
                    list[j].values["x"] = "\(start + width + 4)"
                    list[j].values["w"] = "\(-(start + width + 4))"
                }
            }
        }
        return list
    }
    private func name(_ window: SkinWindow) -> String {
        [.playlist: "Playlist Editor", .library: "Media Library", .video: "Video"][window] ?? "Winamp"
    }

    // The drawer itself needs its script, but the button that opens it does not.
    private func handle(_ id: String, _ node: Node, _ parent: Place, _ window: SkinWindow) throws {
        guard let group = groups[id] else { return }
        var frame = node
        for key in ["w", "h", "relatw", "relath"] where node[key] == nil { frame.values[key] = group[key] }
        let buttons = group.children.filter {
            let id = ($0["id"] ?? "").lowercased()
            return $0.name == "layer" ? id.contains("button") : $0.name == "button" && id.contains("open")
        }
        try walk(buttons, place(frame, in: parent, nil), window, depth: 1)
    }

    private func extras(_ place: Place, _ node: Node) -> SkinBuilder.Options {
        var options: SkinBuilder.Options = ["anchor": place.anchor]
        if let alpha = node.number("alpha"), alpha < 255 { options["opacity"] = max(0, alpha / 255) }
        if node["activealpha"] == "0" { options["when"] = "!active" }
        if node["inactivealpha"] == "0" { options["when"] = "active" }
        return options
    }
    private func limits(_ window: SkinWindow) -> R {
        let size = out.windows[window]?["size"] as? [CGFloat] ?? [0, 0]
        return R(0, 0, size[0], size[1] + (out.windows[window]?["drawer"] as? CGFloat ?? 0))
    }
    @discardableResult
    private func put(
        _ name: String, _ window: SkinWindow, _ place: Place, _ node: Node,
        _ options: SkinBuilder.Options = [:]
    ) -> Bool {
        let r = place.frame.intersection(limits(window))
        guard !r.isNull, r.width >= 1, r.height >= 1, !out.has(name, in: window),
            (out.parts[window]?.count ?? 0) < 700
        else { return false }
        out.place(name, in: window, r, extras(place, node).merging(options) { $1 })
        return true
    }
    private func picture(
        _ window: SkinWindow, _ image: CGImage?, _ place: Place, _ node: Node,
        _ options: SkinBuilder.Options = [:], art: SkinBuilder.Options = [:]
    ) throws {
        guard var image else { return }
        if let clip, node["sysregion"]?.lowercased() == "and", art.isEmpty,
            spend(place.frame.width, place.frame.height)
        {
            let size = place.frame.integral.size
            image =
                SkinBuilder.compose(size) { context, draw in
                    draw(image, R(origin: .zero, size: size))
                    context.setBlendMode(.destinationIn)
                    let start = P(x: clip.1.minX - place.frame.minX, y: clip.1.minY - place.frame.minY)
                    context.beginTransparencyLayer(auxiliaryInfo: nil)
                    context.setBlendMode(.normal)
                    draw(clip.0, R(origin: start, size: clip.1.size))
                    context.endTransparencyLayer()
                } ?? image
        }
        let r = place.frame.intersection(limits(window))
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return }
        if r != place.frame && node["tile"] != "1" && art.isEmpty {
            let x = CGFloat(image.width) / place.frame.width
            let y = CGFloat(image.height) / place.frame.height
            image =
                image.cropping(
                    to: R(
                        (r.minX - place.frame.minX) * x, (r.minY - place.frame.minY) * y, r.width * x,
                        r.height * y)) ?? image
        }
        count += 1
        let name = "picture.p\(count)"
        guard put(name, window, place, node, options) else { return }
        pictures.append((name, image, r, (node["tile"] == "1" ? ["tile": true] : [:]).merging(art) { $1 }))
        if window == .player && !attached { drawerTop = max(drawerTop, r.maxY) }
        if !["active", "!active"].contains(options["when"] as? String ?? "") {
            covered += r.width * r.height * SkinBuilder.opacity(image)
        }
    }

    private func animation(_ window: SkinWindow, _ node: Node, _ parent: Place) throws {
        guard let sheet = image(node["image"]) else { return }
        let width = CGFloat(sheet.width)
        let height = CGFloat(sheet.height)
        let cell = NSSize(
            width: node.number("framewidth") ?? (node.flag("relatw") ? nil : node.number("w")) ?? width,
            height: node.number("frameheight") ?? (node.flag("relath") ? nil : node.number("h")) ?? height)
        let across = cell.width < width
        let length = across ? cell.width : cell.height
        let frames = Int((across ? width : height) / max(1, length))
        guard frames >= 1, frames <= 600,
            let trimmed = sheet.cropping(
                to: across
                    ? R(0, 0, length * CGFloat(frames), height) : R(0, 0, width, length * CGFloat(frames)))
        else { return }
        var art: SkinBuilder.Options = ["frames": frames]
        if across { art["direction"] = "across" }
        let id = (node["id"] ?? "").lowercased()
        // Skins swap their level meter and analyzer in one place. Only one can show.
        if id.contains("vu") && out.has("spectrum", in: window) { return }
        if node.flag("autoplay") {
            art["fps"] = min(40, max(0.1, 1000 / max(1, node.number("speed") ?? 200)))
        } else if id.contains("vu") || id.contains("beat") {
            art["follow"] = "level"
        } else {
            art["fps"] = 0.1
            art["loop"] = false
            art["while"] = "playing"
        }
        try picture(window, trimmed, place(node, in: parent, cell), node, art: frames > 1 ? art : [:])
    }

    private func action(_ node: Node) -> String? {
        let action = (node["action"] ?? "").lowercased()
        let target = ((node["param"] ?? "") + " " + (node["action_target"] ?? "")).lowercased()
        let setting = (node["cfgattrib"] ?? "").lowercased()
        let id = (node["id"] ?? "").lowercased()
        let simple = [
            "prev": "previous", "play": "play", "pause": "pause", "stop": "stop", "next": "next",
            "eject": "open", "eject_url": "url", "eject_dir": "folder", "minimize": "minimize",
            "close": "close", "sysmenu": "menu", "menu": "menu", "controlmenu": "menu", "switch": "shade",
            "eq_toggle": "eq", "eq_auto": "autoEQ", "eq_presets": "presets", "vis_next": "visualization",
            "vis_menu": "visualization", "pe_add": "playlistAdd",
            "pe_rem": "playlistRemove", "pe_sel": "playlistSelect", "pe_misc": "playlistMisc",
            "pe_list": "playlistManage", "wa5:prefs": "menu",
        ]
        if let name = simple[action] { return name }
        if action == "toggle" {
            for (word, name) in [
                ("pl", "playlist"), ("45f3f7c1", "playlist"), ("ml", "library"), ("6b0edf80", "library"),
                ("video", "video"), ("f0816d7b", "video"), ("avs", "video"), ("0000000a", "video"),
            ] where target.contains(word) { return name }
            if ["eq", "equalizer", "guid:eq"].contains(target.trimmingCharacters(in: .whitespaces)) {
                return "drawer"
            }
        }
        for (word, name) in [("shuffle", "shuffle"), ("repeat", "repeat"), ("always on top", "onTop")]
        where setting.contains(word) { return name }
        for (word, name) in [
            ("mute", "mute"), ("shuffle", "shuffle"), ("repeat", "repeat"), ("presets", "presets"),
            ("drawer", "drawer"), ("config", "drawer"),
        ] where id.contains(word) { return name }
        return nil
    }

    private func button(_ window: SkinWindow, _ node: Node, _ parent: Place) throws {
        let normal = image(node["image"])
        let area = place(node, in: parent, size(normal))
        let states = [
            ("", normal), (":pressed", image(node["downimage"])), (":hover", image(node["hoverimage"])),
            (":on", image(node["activeimage"])),
        ]
        var action = action(node)
        if attached {
            if action == "close" { action = "drawer" }
            if action == "shade" || action == "minimize" { action = nil }
        }
        guard let action else {
            unlinked += 1
            try picture(window, normal, area, node)
            return
        }
        let on = [
            "eq": "eq", "autoEQ": "autoEQ", "playlist": "playlist", "library": "library", "video": "video",
            "mute": "muted", "shuffle": "shuffle", "repeat": "repeat", "onTop": "onTop",
        ]
        count += 1
        let name = "button.\(action)\(count)"
        var options: SkinBuilder.Options = ["action": action]
        if let condition = on[action] { options["on"] = condition }
        guard put(name, window, area, node, options) else { return }
        for (state, image) in states { try out.add(name + state, image) }
    }

    private func slider(_ window: SkinWindow, _ node: Node, _ parent: Place) throws {
        let kind = (node["action"] ?? "").lowercased()
        let name: String
        switch kind {
        case "seek": name = "seek"
        case "volume": name = "volume"
        case "pan": name = "balance"
        case "eq_preamp": name = "band.0"
        case "eq_band":
            let param = (node["param"] ?? "").lowercased()
            name = "band.\(param == "preamp" ? 0 : Int(param) ?? 0)"
        default:
            unlinked += 1
            return
        }
        let thumb = image(node["thumb"])
        let vertical = node["orientation"]?.lowercased().hasPrefix("v") == true
        let area = place(node, in: parent, size(thumb))
        let family = name.hasPrefix("band") ? "band" : name
        var options = SkinBuilder.Options()
        let visible = area.frame.intersection(limits(window))
        if let size = size(thumb), size.width >= 2, size.height >= 2,
            size.width <= visible.width || vertical
        {
            options["thumb"] = [size.width, size.height]
        }
        if vertical && family != "band" { options["vertical"] = true }
        guard put(name, window, area, node, options) else { return }
        try out.add("thumb." + family, thumb)
        try out.add("thumb." + family + ":pressed", image(node["downthumb"]))
        try out.add("groove." + family, image(node["barmiddle"]))
        for part in ["thumb.", "groove."] where out.art[part + family] == nil {
            out.art[part + family] = "none"
        }
    }

    private func font(_ id: String?) throws -> String? {
        guard let id = id?.lowercased(), let node = letters[id] else { return nil }
        if let made = madeFonts[id] { return made }
        let name = "f\(madeFonts.count)"
        if node.name == "truetypefont" {
            guard let file = node["file"].flatMap({ find($0, from: root) }),
                ["ttf", "otf"].contains((file as NSString).pathExtension),
                let data = try? archive.read(files[file]!, limit: SkinFile.fileLimit)
            else { return nil }
            let target = "images/\(name)." + (file as NSString).pathExtension
            try data.write(to: out.folder.appendingPathComponent(target))
            out.fonts[name] = ["file": target, "scale": 0.8]
        } else {
            guard let sheet = image(node["file"]), let width = node.number("charwidth"),
                let height = node.number("charheight"), (3...1000).contains(width),
                (3...1000).contains(height), CGFloat(sheet.width * sheet.height) / (width * height) < 4096
            else { return nil }
            out.fonts[name] = [
                "image": try out.write(sheet), "cell": [width, height], "height": height,
                "spacing": max(-1000, min(1000, node.number("hspacing") ?? 0)),
                "characters": [
                    SkinBuilder.letters, "0123456789….:()-'!_+\\/[]^&%,=$#", "ÅÖÄ?*",
                ],
            ]
        }
        madeFonts[id] = name
        return name
    }

    private func text(_ window: SkinWindow, _ node: Node, _ parent: Place) throws {
        let display = node.name == "songticker" ? "songname" : (node["display"] ?? "").lowercased()
        let id = (node["id"] ?? "").lowercased()
        let height = node.number("fontsize") ?? 11
        let known = node["text"] ?? node["default"] ?? ""
        let area = place(
            node, in: parent,
            NSSize(
                width: known.isEmpty ? max(40, parent.frame.width / 3) : words(known, height),
                height: height + 2))
        var options: SkinBuilder.Options = [:]
        let made = try font(node["font"])
        if let made { options["font"] = made }
        if let color = color(node["color"], node["gammagroup"]) { options["color"] = color }
        options["align"] =
            ["center", "right"].first { $0 == node["align"]?.lowercased() }
            ?? (display == "pe_info" ? "center" : "left")
        let size = made == nil ? height * 0.8 : height
        options["size"] = min(200, max(3, size))
        let templates = [
            "songtitle": "{title}", "songartist": "{artist}", "songbitrate": "{kbps}",
            "songsamplerate": "{khz}", "songlength": "{duration}", "timeelapsed": "{elapsed}",
            "timeremaining": "{remaining}", "pe_info": "{selected}/{total}",
        ]
        if display == "time", put("clock", window, area, node, options) { return }
        if display == "songname" || display == "songinfo_localise" {
            if put("title", window, area, node, options) { return }
        }
        var line = display == "time" ? "{elapsed}" : display == "songname" ? "{song}" : templates[display]
        if line == nil && id.contains("bitrate") { line = "{kbps}" }
        if line == nil && (id.contains("frequency") || id.contains("samplerate")) { line = "{khz}" }
        if line == nil {
            line = node["text"] ?? node["default"]
            if line?.hasPrefix(":") == true || line?.hasPrefix("(_") == true { line = nil }
            if line == nil && id == "window.titlebar.title" {
                line = name(window)
            }
        }
        guard let line, !line.isEmpty else { return }
        count += 1
        put("text.t\(count)", window, area, node, options.merging(["text": line]) { $1 })
    }

    private func holder(_ window: SkinWindow, _ area: Place) {
        func put(_ name: String, _ window: SkinWindow, _ place: Place, _ node: Node) {
            self.put(name, window, place, node, ["layer": 95])
        }
        let node = Node(name: "", values: [:])
        switch window {
        case .playlist: put("list", window, area, node)
        case .video: put("screen", window, area, node)
        case .library:
            let r = area.frame
            guard r.width > 260, r.height > 90 else { return }
            let side: CGFloat = 150
            func part(_ frame: R, _ across: SkinLayout.Anchor, _ down: SkinLayout.Anchor) -> Place {
                Place(frame: frame, across: across, down: down)
            }
            put(
                "search", window, part(R(r.minX + side + 3, r.minY + 1, r.width - side - 4, 19), .both, .low),
                node)
            put("sidebar", window, part(R(r.minX, r.minY, side, r.height - 22), .low, .both), node)
            put(
                "list", window,
                part(R(r.minX + side + 3, r.minY + 22, r.width - side - 3, r.height - 44), .both, .both), node
            )
            var x = r.minX + 2
            for (name, width) in [
                ("cap.libraryMenu", 68.0), ("cap.play", 50), ("cap.enqueue", 72), ("cap.bookmark", 80),
                ("cap.remove", 68), ("cap.filter", 66),
            ] where x + width < r.maxX {
                put(name, window, part(R(x, r.maxY - 20, width, 18), .low, .high), node)
                x += width + 3
            }
        default: break
        }
    }
}
