import AppKit

struct SkinError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

extension SkinPart {
    // The name used in skin.json and the color the vector artwork uses for the middle of
    // that surface. Text has no reference and takes the skin's color exactly.
    var entry: (name: String, reference: Int?) {
        switch self {
        case .body: ("case", 0xcbd2df)
        case .shelf: ("shelf", 0xdadfe9)
        case .bolt: ("logo", 0xffb800)
        case .title: ("titlebar", 0x23365c)
        case .titleInk: ("titlebarText", 0xe1e5ed)
        case .trim: ("trim", 0xa4afc3)
        case .menu: ("menu", 0xeff2f7)
        case .menuInk: ("menuText", nil)
        case .key: ("buttons", 0xe4e7ee)
        case .hover: ("buttonsHover", 0xd7e7ff)
        case .keyInk: ("buttonText", nil)
        case .active: ("activeIcon", 0x4488e0)
        case .glow: ("lampGlow", nil)
        case .scroll: ("scrollbar", 0xd7dbe4)
        case .led: ("lamp", 0x409fff)
        case .progress: ("progress", 0x315694)
        case .display: ("display", 0x294980)
        case .digits: ("displayText", nil)
        case .spectrum: ("spectrum", nil)
        case .ticker: ("ticker", 0x142c5a)
        case .tickerInk: ("tickerText", nil)
        case .shadeInk: ("windowshadeText", nil)
        case .text: ("caseText", nil)
        case .scale: ("equalizerText", nil)
        case .config: ("shelfText", nil)
        case .list: ("list", 0x1c3d7d)
        case .listInk: ("listText", nil)
        case .playing: ("listPlayingText", nil)
        case .selection: ("selection", 0x6788c9)
        case .selectedInk: ("selectionText", nil)
        }
    }
}

private func blend(_ first: Int, _ second: Int, _ amount: Double) -> Int {
    [16, 8, 0].reduce(0) { result, shift in
        let a = Double((first >> shift) & 255)
        let b = Double((second >> shift) & 255)
        return result | Int((a + (b - a) * amount).rounded()) << shift
    }
}

private func contrasting(_ surface: Int, _ preferred: Int? = nil) -> Int {
    let level = NSColor(srgb: surface).luminance
    if let preferred {
        let ink = NSColor(srgb: preferred).luminance
        if (max(level, ink) + 0.05) / (min(level, ink) + 0.05) >= 4.5 { return preferred }
    }
    return level > 0.179 ? 0x000000 : 0xffffff
}

extension String {
    var oneLine: String {
        components(separatedBy: .newlines.union(.controlCharacters)).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

// A skin is a folder, or a zip of one, holding skin.json and the files it names.
struct SkinFile {
    static let fileName = "skin.json"
    static let packageType = "wampskin"
    private static let imageTypes = ["svg", "png", "jpg", "jpeg", "webp", "gif", "bmp"]
    private static let fontTypes = ["ttf", "otf", "ttc"]
    private static let soundTypes = ["wav", "aif", "aiff", "mp3", "m4a", "caf"]
    static let fileLimit = 16 << 20
    static func fits(_ width: Int, _ height: Int) -> Bool {
        max(width, height) <= 16384 && width * height <= 8192 * 8192
    }
    let name: String
    let author: String
    private(set) var warnings: [String] = []
    private var colors = [SkinPart: [Int]]()
    private var meter: [Int] = []
    private var corners: CGFloat?
    private var onePlayButton = false
    private(set) var layouts = [SkinWindow: SkinLayout]()
    private var margins = [SkinWindow: NSEdgeInsets]()
    private struct Art {
        let name: String
        var image: String?
        var scale: CGFloat = 1
        var slice: [CGFloat] = []
        var tile = false
        var isWhole = false
        var isFilled = false
        var tint = false
        var motion = SkinMotion()
    }
    private struct Face {
        var file: String
        var scale: CGFloat = 1
        var rows: [String] = []
        var cell = NSSize.zero
        var spacing: CGFloat = 0
        var widths = [Character: CGFloat]()
        var height: CGFloat?
        var tint = false
    }
    private var art: [Art] = []
    private var fonts = [String: Face]()
    private var sounds = [String: String]()
    private(set) var script: String?
    private var rows = [SkinRow.Kind: SkinLayout]()
    private var heights = [SkinRow.Kind: CGFloat]()
    private var menu = SkinMenuStyle()
    private var shaders: [(visual: SkinVisualizer, images: [String])] = []
    // Everything an installed copy needs.
    var files: [String] {
        Set(art.compactMap(\.image) + fonts.values.map(\.file) + sounds.values + [script].compactMap { $0 }
            + shaders.flatMap { [$0.visual.file] + $0.images })
            .sorted()
    }

    init(_ data: Data) throws {
        let parsed: Any
        do { parsed = try JSONSerialization.jsonObject(with: data) } catch {
            let detail = (error as NSError).userInfo[NSDebugDescriptionErrorKey] as? String
            throw SkinError("skin.json: " + (detail ?? error.localizedDescription))
        }
        guard let root = parsed as? [String: Any] else { throw SkinError("skin.json must hold an object") }
        if let format = root["format"] as? Int, format > 1 {
            throw SkinError("This skin needs a newer version of Winamp")
        }
        let title = (root["name"] as? String ?? "").oneLine
        guard !title.isEmpty, title.count <= 60 else {
            throw SkinError("skin.json: \"name\" must have 1 to 60 characters")
        }
        name = title
        author = String((root["author"] as? String ?? "").oneLine.prefix(200))
        for key in root.keys.sorted()
        where ![
            "format", "name", "author", "colors", "corners", "onePlayButton", "art", "layout", "windows", "fonts", "sounds",
            "script", "rows", "menu", "visualizers",
        ]
        .contains(key) {
            warnings.append("\"\(key)\" is not a known setting")
        }
        if let value = root["corners"] {
            guard let radius = value as? Double, (0...12).contains(radius) else {
                throw SkinError("skin.json: \"corners\" must be a number from 0 to 12")
            }
            corners = radius
        }
        if let value = root["onePlayButton"] {
            guard let value = value as? Bool else {
                throw SkinError("skin.json: \"onePlayButton\" must be true or false")
            }
            onePlayButton = value
        }
        try readColors(root["colors"] ?? [String: Any]())
        try readArt(root["art"] ?? [String: Any]())
        try readFonts(root["fonts"] ?? [String: Any]())
        try readSounds(root["sounds"] ?? [String: Any]())
        if let value = root["script"] {
            guard let path = value as? String, Self.isSafe(path, ["js"]) else {
                throw SkinError("skin.json: \"script\" needs a .js file inside the skin folder")
            }
            script = path
        }
        if let value = root["layout"] {
            layouts[.player] = try SkinLayout(value, for: .player, warnings: &warnings)
        }
        try readWindows(root["windows"] ?? [String: Any]())
        try readRows(root["rows"] ?? [String: Any]())
        try readMenu(root["menu"] ?? [String: Any]())
        try readShaders(root["visualizers"] ?? [Any]())
        for part in (Array(layouts.values) + Array(rows.values)).flatMap(\.parts) {
            guard let font = part.font, fonts[font] == nil else { continue }
            throw SkinError("skin.json: \"\(part.name)\" uses font \"\(font)\", which is not in \"fonts\"")
        }
    }

    static func color(_ text: String) -> Int? {
        let hex = text.hasPrefix("#") ? text.dropFirst() : text[...]
        return hex.count == 6 && hex.allSatisfy(\.isHexDigit) ? Int(hex, radix: 16) : nil
    }

    private mutating func readRows(_ value: Any) throws {
        guard let entries = value as? [String: Any] else { throw SkinError("skin.json: \"rows\" must be an object") }
        for (key, value) in entries.sorted(by: { $0.key < $1.key }) {
            guard let kind = SkinRow.Kind(rawValue: key), SkinRow.Kind.layouts.contains(kind) else {
                throw SkinError("skin.json: rows can hold \"playlist\", \"player\" and \"library\", not \"\(key)\"")
            }
            if let options = value as? [String: Any], options.count == 1, let height = options["height"] {
                guard let height = height as? Double, (14...200).contains(height) else {
                    throw SkinError("skin.json: rows.\(key) needs a height from 14 to 200")
                }
                setHeight(kind, height)
                continue
            }
            let row = try SkinLayout(value, for: .playlist, row: kind, warnings: &warnings)
            guard row.size.height <= 200 else { throw SkinError("skin.json: rows.\(key) can be up to 200 tall") }
            rows[kind] = row
            setHeight(kind, row.size.height)
        }
    }
    private mutating func setHeight(_ kind: SkinRow.Kind, _ height: CGFloat) {
        heights[kind] = height
        if let window = SkinWindow(rawValue: kind.rawValue) { layouts[window]?.setRow(height) }
    }

    private mutating func readMenu(_ value: Any) throws {
        guard let options = value as? [String: Any] else { throw SkinError("skin.json: \"menu\" must be an object") }
        let known: [(String, ClosedRange<Double>, WritableKeyPath<SkinMenuStyle, CGFloat>)] = [
            ("row", 12...80, \.row), ("separator", 1...40, \.separator), ("edge", 0...60, \.edge),
            ("text", 0...120, \.text), ("width", 80...400, \.width),
        ]
        for (key, value) in options {
            guard let (_, range, path) = known.first(where: { $0.0 == key }) else {
                warnings.append("Menu has an unknown setting \"\(key)\"")
                continue
            }
            guard let number = value as? Double, range.contains(number) else {
                throw SkinError("skin.json: menu needs \(key) from \(range.lowerBound) to \(range.upperBound)")
            }
            menu[keyPath: path] = number
        }
    }

    private mutating func readShaders(_ value: Any) throws {
        guard let entries = value as? [Any], entries.count <= 40 else {
            throw SkinError("skin.json: \"visualizers\" must be a list of up to 40")
        }
        shaders = try entries.map { entry in
            let options = entry as? [String: Any] ?? ["shader": entry]
            guard let file = options["shader"] as? String, Self.isSafe(file, ["metal"]) else {
                throw SkinError("skin.json: each visualizer needs a \"shader\" ending in .metal inside the skin folder")
            }
            let name = String((options["name"] as? String ?? (file as NSString).lastPathComponent).prefix(60))
            func wrong(_ message: String) -> SkinError { SkinError("skin.json: visualizer \"\(name)\" \(message)") }
            var visual = SkinVisualizer(name: name, file: file, source: "")
            for key in options.keys.sorted()
            where !["name", "shader", "images", "points", "shape", "blend", "layer"].contains(key) {
                warnings.append("Visualizer \"\(name)\" has an unknown setting \"\(key)\"")
            }
            let images = options["images"] as? [String] ?? []
            guard options["images"] == nil || (1...4).contains(images.count),
                images.allSatisfy({ Self.isSafe($0, Self.imageTypes.filter { $0 != "svg" }) })
            else { throw wrong("needs images as a list of 1 to 4 pictures, not SVG, inside the skin folder") }
            if let value = options["points"] {
                guard let points = value as? Int, (1...SkinVisualizer.mostPoints).contains(points) else {
                    throw wrong("needs points from 1 to \(SkinVisualizer.mostPoints)")
                }
                visual.points = points
            }
            func choice<T: CaseIterable & RawRepresentable>(_ key: String, _ standard: T) throws -> T
            where T.RawValue == String {
                guard let value = options[key] else { return standard }
                guard let found = (value as? String).flatMap(T.init) else {
                    throw wrong("needs \(key) to be one of " + T.allCases.map(\.rawValue).joined(separator: ", "))
                }
                return found
            }
            visual.shape = try choice("shape", visual.shape)
            visual.blend = try choice("blend", visual.blend)
            visual.layer = try choice("layer", visual.layer)
            return (visual, images)
        }
    }

    private mutating func readWindows(_ value: Any) throws {
        guard let entries = value as? [String: Any] else {
            throw SkinError("skin.json: \"windows\" must be an object")
        }
        for (key, value) in entries.sorted(by: { $0.key < $1.key }) {
            guard let window = SkinWindow(rawValue: key) else {
                warnings.append("Window \"\(key)\" is not a known name")
                continue
            }
            guard let options = value as? [String: Any], let edges = options["frame"] else {
                guard window != .dialog else {
                    throw SkinError("skin.json: windows.dialog takes a \"frame\", not a layout")
                }
                layouts[window] = try SkinLayout(value, for: window, warnings: &warnings)
                continue
            }
            guard let edges = edges as? [Double], edges.count == 4, window != .windowshade,
                edges.allSatisfy({ (0...400).contains($0) }), options.count == 1
            else {
                throw SkinError(
                    "skin.json: windows.\(key) needs \"frame\" as [top, right, bottom, left] and nothing else"
                )
            }
            margins[window] = NSEdgeInsets(
                top: edges[0], left: edges[3], bottom: edges[2], right: edges[1])
        }
    }

    private mutating func readFonts(_ value: Any) throws {
        guard let entries = value as? [String: Any] else {
            throw SkinError("skin.json: \"fonts\" must be an object")
        }
        for (key, value) in entries {
            func wrong(_ text: String) -> SkinError { SkinError("skin.json: font \"\(key)\" " + text) }
            let options = value as? [String: Any] ?? ["file": value]
            if let image = options["image"] as? String {
                guard Self.isSafe(image, Self.imageTypes), !image.lowercased().hasSuffix(".svg"),
                    let rows = options["characters"] as? [String], !rows.isEmpty,
                    let cell = options["cell"] as? [Double], cell.count == 2, cell.allSatisfy({ (1...4800).contains($0) })
                else { throw wrong("needs an image, its rows of characters and the cell as [width, height]") }
                var face = Face(file: image)
                func number(_ value: Double, _ range: ClosedRange<Double>, _ name: String) throws -> CGFloat {
                    guard range.contains(value) else {
                        throw wrong("needs \(name) from \(range.lowerBound) to \(range.upperBound)")
                    }
                    return value
                }
                face.rows = rows
                face.cell = NSSize(width: cell[0], height: cell[1])
                face.spacing = try number(options["spacing"] as? Double ?? 0, -4800...4800, "spacing")
                for (letter, width) in options["widths"] as? [String: Double] ?? [:] {
                    if let c = letter.first { face.widths[c] = try number(width, 0...4800, "widths") }
                }
                face.height = try (options["height"] as? Double).map { try number($0, 1...1200, "height") }
                face.tint = options["tint"] as? Bool ?? false
                fonts[key] = face
                continue
            }
            guard let file = options["file"] as? String, Self.isSafe(file, Self.fontTypes) else {
                throw wrong("needs a TTF or OTF file inside the skin folder")
            }
            let scale = options["scale"] as? Double ?? 1
            guard (0.2...5).contains(scale) else { throw wrong("needs a scale from 0.2 to 5") }
            fonts[key] = Face(file: file, scale: scale)
        }
    }

    private mutating func readSounds(_ value: Any) throws {
        guard let entries = value as? [String: Any], entries.count <= 60 else {
            throw SkinError("skin.json: \"sounds\" must be an object with up to 60 sounds")
        }
        for (key, value) in entries {
            guard let file = value as? String, Self.isSafe(file, Self.soundTypes) else {
                throw SkinError(
                    "skin.json: sound \"\(key)\" needs a WAV, AIFF, MP3 or M4A file inside the skin folder")
            }
            sounds[key] = file
        }
    }

    private mutating func readColors(_ value: Any) throws {
        guard let entries = value as? [String: Any] else {
            throw SkinError("skin.json: \"colors\" must be an object")
        }
        let parts = Dictionary(uniqueKeysWithValues: SkinPart.allCases.map { ($0.entry.name, $0) })
        for (key, value) in entries.sorted(by: { $0.key < $1.key }) {
            guard let part = parts[key] else {
                warnings.append("Color \"\(key)\" is not a known name")
                continue
            }
            let list = value as? [String] ?? (value as? String).map { [$0] } ?? []
            let values = list.compactMap(Self.color)
            guard !values.isEmpty, values.count == list.count else {
                throw SkinError("skin.json: color \"\(key)\" must look like \"#1A2B3C\"")
            }
            if part == .spectrum {
                meter = values.count > 1 ? values : []
                colors[part] = [values[0]]
            } else if values.count == 1 || (values.count == 3 && part.entry.reference != nil) {
                colors[part] = values
            } else {
                throw SkinError(
                    "skin.json: color \"\(key)\" takes "
                        + (part.entry.reference == nil
                            ? "one color" : "one color or [shadow, middle, highlight]"))
            }
        }
    }

    private mutating func readArt(_ value: Any) throws {
        guard let entries = value as? [String: Any] else {
            throw SkinError("skin.json: \"art\" must be an object")
        }
        for (key, value) in entries.sorted(by: { $0.key < $1.key }) {
            guard SkinArt.recognizes(key) else {
                warnings.append("Art \"\(key)\" is not a known name")
                continue
            }
            if value as? String == "none" {
                art.append(Art(name: key))
                continue
            }
            let options = value as? [String: Any] ?? ["image": value]
            guard let image = options["image"] as? String, Self.isSafe(image, Self.imageTypes) else {
                throw SkinError(
                    "skin.json: art \"\(key)\" needs an SVG, PNG, JPEG, WebP or GIF file inside the skin folder"
                )
            }
            let scale = options["scale"] as? Double ?? 1
            let slice = options["slice"] as? [Double] ?? []
            guard (0.01...16).contains(scale) else {
                throw SkinError("skin.json: art \"\(key)\" needs a scale from 0.01 to 16")
            }
            guard options["slice"] == nil || (slice.count == 4 && slice.allSatisfy { $0 >= 0 }) else {
                throw SkinError("skin.json: art \"\(key)\" needs slice as [top, right, bottom, left]")
            }
            art.append(
                Art(
                    name: key, image: image, scale: scale, slice: slice.map { CGFloat($0) },
                    tile: options["tile"] as? Bool ?? false, isWhole: options["whole"] as? Bool ?? false,
                    isFilled: options["fill"] as? Bool ?? false,
                    tint: options["tint"] as? Bool ?? false,
                    motion: try readMotion(key, options)))
        }
        guard Set(art.compactMap(\.image)).count <= 1000 else {
            throw SkinError("skin.json: a skin can use up to 1000 images")
        }
    }

    private mutating func readMotion(_ key: String, _ options: [String: Any]) throws -> SkinMotion {
        func wrong(_ text: String) -> SkinError { SkinError("skin.json: art \"\(key)\" " + text) }
        let known = [
            "image", "scale", "slice", "tile", "whole", "fill", "tint", "frames", "direction", "fps", "spin", "follow", "turn", "move",
            "grow", "while", "loop", "smooth",
        ]
        for option in options.keys.sorted() where !known.contains(option) {
            warnings.append("Art \"\(key)\" has an unknown option \"\(option)\"")
        }
        var motion = SkinMotion()
        if let value = options["frames"] {
            guard let frames = value as? Int, (1...600).contains(frames) else {
                throw wrong("needs frames from 1 to 600")
            }
            motion.frames = frames
        }
        motion.horizontal = options["direction"] as? String == "across"
        if let value = options["fps"] {
            guard let fps = value as? Double, (0.1...40).contains(fps) else {
                throw wrong("needs fps from 0.1 to 40")
            }
            motion.fps = fps
        }
        motion.spin = options["spin"] as? Double ?? 0
        guard abs(motion.spin) <= 36_000 else { throw wrong("needs spin from -36000 to 36000") }
        if let value = options["follow"] {
            guard let follow = value as? String, SkinMotion.values.contains(follow) else {
                throw wrong("needs follow to be one of " + SkinMotion.values.joined(separator: ", "))
            }
            motion.follow = follow
        }
        func pair(_ name: String) throws -> [CGFloat] {
            guard let value = options[name] else { return [] }
            guard let list = value as? [Double], list.count == 2, motion.follow != nil,
                list.allSatisfy({ abs($0) <= 100_000 })
            else {
                throw wrong("needs \(name) as two numbers, together with follow")
            }
            return list.map { CGFloat($0) }
        }
        motion.turn = try pair("turn")
        motion.move = try pair("move")
        motion.grow = try pair("grow")
        motion.playing = options["while"] as? String == "playing"
        motion.once = options["loop"] as? Bool == false
        motion.sharp = options["smooth"] as? Bool == false
        return motion
    }

    private static func isSafe(_ path: String, _ types: [String]) -> Bool {
        path.count <= 200 && path.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9 _.\/-]*/) != nil
            && !path.split(separator: "/", omittingEmptySubsequences: false).contains {
                $0.isEmpty || $0.hasPrefix(".")
            } && types.contains((path as NSString).pathExtension.lowercased())
    }

    func outline(in folder: URL) -> SkinTheme {
        SkinTheme(name, folder: folder, tones: tones(), content: SkinContent(), isLoaded: false)
    }
    func theme(in folder: URL, progress: ((Double) -> Void)? = nil) throws -> SkinTheme {
        let base = folder.resolvingSymlinksInPath().path + "/"
        var contents = [String: Data]()
        var total = 0
        for file in files {
            let url = folder.appendingPathComponent(file).resolvingSymlinksInPath()
            guard url.path.hasPrefix(base), url.isRegularFile,
                let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            else { throw SkinError(file + " is missing from the skin folder") }
            guard size <= Self.fileLimit else { throw SkinError(file + " is larger than 16 MB") }
            total += size
            guard total <= SkinArchive.limit else { throw SkinError("The files of this skin are larger than 128 MB") }
            contents[file] = try Data(contentsOf: url)
        }
        func reading<T>(_ file: String, _ body: (Data) throws -> T) throws -> T {
            do { return try body(contents[file]!) } catch {
                throw SkinError(file + " " + error.localizedDescription)
            }
        }
        var content = SkinContent(
            meter: meter, corners: corners, onePlayButton: onePlayButton, layouts: layouts, margins: margins)
        for (i, entry) in art.enumerated() {
            progress?(Double(i) / Double(art.count))
            guard let image = entry.image else {
                content.art[entry.name] = .hidden
                continue
            }
            content.art[entry.name] = try reading(image) {
                try SkinArt(
                    data: $0, svg: image.lowercased().hasSuffix(".svg"), scale: entry.scale,
                    slice: entry.slice, tile: entry.tile, isWhole: entry.isWhole, isFilled: entry.isFilled, tint: entry.tint,
                    motion: entry.motion)
            }
        }
        for (name, face) in fonts {
            content.fonts[name] = try reading(face.file) {
                face.rows.isEmpty
                    ? try .letters($0, scale: face.scale)
                    : .glyphs(
                        try SkinGlyphs(
                            $0, rows: face.rows, cell: face.cell, spacing: face.spacing, widths: face.widths,
                            height: face.height, tint: face.tint))
            }
        }
        for (name, file) in sounds {
            content.sounds[name] = try reading(file) {
                guard let sound = NSSound(data: $0) else { throw SkinError("is not a readable sound") }
                return sound
            }
        }
        if let script {
            guard let text = String(data: contents[script]!, encoding: .utf8), text.utf8.count <= 1 << 20
            else {
                throw SkinError(script + " must be UTF-8 text up to 1 MB")
            }
            content.script = text
        }
        content.rows = rows
        content.heights = heights
        content.menu = menu
        content.visualizers = try shaders.map { visual, images in
            var visual = visual
            guard let text = String(data: contents[visual.file]!, encoding: .utf8), text.utf8.count <= 1 << 18 else {
                throw SkinError(visual.file + " must be UTF-8 text up to 256 KB")
            }
            visual.source = text
            visual.images = try images.map { try reading($0) { try SkinPicture($0) } }
            return visual
        }
        return SkinTheme(name, folder: folder, tones: tones(), content: content)
    }

    // A skin can name as few colors as it likes. The rest follow the surfaces they sit on.
    private func tones() -> [SkinPart: Tone] {
        func given(_ part: SkinPart) -> Int? {
            colors[part].map { $0.count == 3 ? $0[1] : $0[0] }
        }
        func value(_ part: SkinPart) -> Int? {
            if let color = given(part) { return color }
            func ink(on surface: SkinPart) -> Int? { value(surface).map { contrasting($0) } }
            switch part {
            case .body, .bolt, .display, .led: return nil
            case .shelf: return value(.body).map { blend($0, 0xffffff, 0.12) }
            case .title: return value(.body).map { blend($0, 0x000000, 0.55) }
            case .titleInk: return ink(on: .title)
            case .trim: return value(.body)
            case .menu: return value(.body).map { blend($0, 0xffffff, 0.2) }
            case .menuInk: return ink(on: .menu)
            case .key: return value(.body).map { blend($0, 0xffffff, 0.14) }
            case .hover: return value(.key).map { blend($0, 0xffffff, 0.2) }
            case .keyInk: return ink(on: .key)
            case .scroll: return value(.key)
            case .active, .glow, .progress: return value(.led)
            case .digits: return ink(on: .display)
            case .spectrum, .tickerInk, .shadeInk: return value(.digits)
            case .ticker: return value(.display).map { blend($0, 0x000000, 0.3) }
            case .text: return ink(on: .body)
            case .scale: return value(.body).map { contrasting(blend($0, 0x000000, 0.35)) }
            case .config: return ink(on: .shelf)
            case .list: return value(.display)
            case .listInk: return value(.list).map { contrasting($0, value(.digits)) }
            case .playing:
                guard let list = value(.list), let ink = value(.listInk) else { return nil }
                return contrasting(list, blend(ink, value(.led) ?? 0x409fff, 0.45))
            case .selection:
                guard let list = value(.list), let ink = value(.listInk) else { return nil }
                return blend(list, ink, 0.35)
            case .selectedInk: return ink(on: .selection)
            }
        }
        var result = [SkinPart: Tone]()
        for part in SkinPart.allCases {
            guard let color = value(part) else {
                result[part] = Tone([0, 0, 0, 0, 0])
                continue
            }
            let range = colors[part].flatMap { $0.count == 3 ? $0 : nil }
            result[part] = Tone(
                color, reference: part.entry.reference, shadow: range?[0], highlight: range?[2])
        }
        return result
    }
}
