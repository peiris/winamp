import AppKit
import ImageIO

enum ArtMatch { case none, family, own }

// How an image changes. It runs on time, or follows a value from 0 to 1.
struct SkinMotion {
    static let values = [
        "volume", "seek", "balance", "offcenter", "band", "level", "bass", "mid", "treble",
    ]
    var frames = 1
    var horizontal = false
    var fps = 12.0
    var spin = 0.0
    var follow: String?
    var turn: [CGFloat] = []
    var move: [CGFloat] = []
    var grow: [CGFloat] = []
    var playing = false
    var once = false
    var sharp = false
    var followsSound: Bool { ["level", "bass", "mid", "treble", "seek"].contains(follow ?? "") }
}

// Artwork stretches to its part unless the skin asks for fixed edges or tiles.
// Composite each size once in device pixels so SVG stays sharp at every scale.
final class SkinArt {
    static let hidden = SkinArt()
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 256 << 20
        return cache
    }()
    private let id = UUID().uuidString
    private let image: NSImage?
    private let source: CGImageSource?
    private let delays: [Double]
    private let pixels: NSSize
    private let units: NSSize
    private let slice: [CGFloat]
    private let tile: Bool
    private let isWhole: Bool
    private let isFilled: Bool
    let tint: Bool
    let motion: SkinMotion
    private let started = Date()
    private var sheet: CGImage?

    private init() {
        image = nil
        source = nil
        delays = []
        pixels = .zero
        units = .zero
        slice = []
        tile = false
        isWhole = false
        isFilled = false
        tint = false
        motion = SkinMotion()
    }
    init(
        data: Data, svg: Bool, scale: CGFloat, slice: [CGFloat], tile: Bool, isWhole: Bool = false,
        isFilled: Bool = false, tint: Bool = false, motion: SkinMotion = SkinMotion()
    ) throws {
        var image: NSImage?
        var pixels = NSSize.zero
        var source: CGImageSource?
        var delays = [Double]()
        if svg {
            guard let drawing = NSImage(data: data), drawing.isValid else {
                throw SkinError("is not a readable image")
            }
            image = drawing
            pixels = drawing.size
            guard !drawing.representations.contains(where: { $0 is NSBitmapImageRep || $0 is NSPDFImageRep }) else {
                throw SkinError("is not an SVG drawing")
            }
            guard (1...16384).contains(pixels.width), (1...16384).contains(pixels.height) else {
                throw SkinError("needs a size from 1 to 16384")
            }
        } else {
            guard let file = CGImageSourceCreateWithData(data as CFData, nil),
                let info = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
                let width = info[kCGImagePropertyPixelWidth] as? Int,
                let height = info[kCGImagePropertyPixelHeight] as? Int
            else { throw SkinError("is not a readable image") }
            guard SkinFile.fits(width, height) else { throw SkinError("has too many pixels") }
            pixels = NSSize(width: width, height: height)
            source = file
            let count = CGImageSourceGetCount(file)
            if count > 1 {
                guard count <= 600 else { throw SkinError("has more than 600 frames") }
                delays = (0..<count).map { Self.delay(file, $0) }
            }
        }
        if motion.frames > 1 {
            delays = []
            let length = motion.horizontal ? pixels.width : pixels.height
            guard Int(length) % motion.frames == 0 || svg else {
                throw SkinError("does not divide into \(motion.frames) equal frames")
            }
            if motion.horizontal {
                pixels.width /= CGFloat(motion.frames)
            } else {
                pixels.height /= CGFloat(motion.frames)
            }
        }
        guard pixels.width >= 1, pixels.height >= 1 else { throw SkinError("has no size") }
        self.image = image
        self.source = source
        self.delays = delays
        self.pixels = pixels
        self.motion = motion
        units = NSSize(width: pixels.width / scale, height: pixels.height / scale)
        self.slice = slice.map { $0 / scale }
        self.tile = tile
        self.isWhole = isWhole
        self.isFilled = isFilled
        self.tint = tint
        if svg {
            image?.size = NSSize(
                width: pixels.width * (motion.horizontal ? CGFloat(motion.frames) : 1),
                height: pixels.height * (motion.horizontal ? 1 : CGFloat(motion.frames)))
        }
        if !slice.isEmpty, slice[0] + slice[2] > pixels.height || slice[1] + slice[3] > pixels.width {
            throw SkinError("is smaller than its slice")
        }
        if tile, min(units.width, units.height) < 0.5 { throw SkinError("is too small to tile") }
    }

    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
        for (group, keys) in [
            (
                kCGImagePropertyGIFDictionary,
                [kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime]
            ),
            (
                kCGImagePropertyPNGDictionary,
                [kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime]
            ),
            (
                kCGImagePropertyWebPDictionary,
                [kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime]
            ),
        ] {
            let values = info[group] as? [CFString: Any] ?? [:]
            if let value = keys.compactMap({ values[$0] as? Double }).first(where: { $0 > 0 }) {
                return max(0.02, value)
            }
        }
        return 0.1
    }

    // The length of a scroll handle that keeps the proportions of its picture.
    func handleLength(width: CGFloat) -> CGFloat? {
        guard isWhole, pixels.width > 0, pixels.height > 0 else { return nil }
        return width * max(pixels.width, pixels.height) / min(pixels.width, pixels.height)
    }
    var count: Int { max(motion.frames, delays.count) }
    var isAnimated: Bool {
        motion.followsSound || motion.spin != 0 || (motion.follow == nil && count > 1)
    }
    var interval: Double {
        if motion.spin != 0 || motion.followsSound { return 1.0 / 40 }
        return delays.min() ?? 1 / max(0.1, motion.fps)
    }
    private var time: Double {
        motion.playing ? app.playingTime : SkinPreview.isRequested ? 0 : -started.timeIntervalSinceNow
    }
    private func frame(_ value: CGFloat?, _ time: Double) -> Int {
        guard count > 1 else { return 0 }
        if let value { return min(count - 1, max(0, Int((value * CGFloat(count - 1)).rounded()))) }
        if delays.isEmpty {
            let step = Int(time * motion.fps)
            return motion.once ? min(step, count - 1) : step % count
        }
        let length = delays.reduce(0, +)
        var rest = motion.once ? min(time, length - 0.001) : time.truncatingRemainder(dividingBy: length)
        for (i, delay) in delays.enumerated() {
            if rest < delay { return i }
            rest -= delay
        }
        return count - 1
    }

    func draw(in rect: R, change: SkinChange? = nil, ink: NSColor? = nil) {
        guard image != nil || source != nil, let cg = NSGraphicsContext.current?.cgContext else { return }
        var sample = Surface.Sample(time: time, value: motion.follow.map { CGFloat(app.skinValue($0)) })
        if isAnimated, let view = Surface.painting { sample = view.animate(view.placed(rect), self, sample) }
        let (time, value) = (sample.time, sample.value)
        let rect = cg.snapped(rect)
        let matrix = cg.deviceMatrix
        let across = (rect.width * hypot(matrix.a, matrix.b)).rounded()
        let down = (rect.height * hypot(matrix.c, matrix.d)).rounded()
        guard (1...16384).contains(across), (1...16384).contains(down), across * down <= 40_000_000 else { return }
        let (width, height) = (Int(across), Int(down))
        let index = change?.frame.map { min(count - 1, max(0, $0)) } ?? frame(value, time)
        let key = "\(id) \(index) \(width) \(height)" as NSString
        guard let picture = Self.cache.object(forKey: key) ?? compose(rect.size, width, height, index) else {
            return
        }
        Self.cache.setObject(picture, forKey: key, cost: width * height * 4)
        cg.saveGState()
        defer { cg.restoreGState() }
        let amount = value ?? 0
        if motion.move.count == 2 { cg.translateBy(x: motion.move[0] * amount, y: motion.move[1] * amount) }
        var degrees =
            motion.spin == 0 ? 0 : CGFloat((time * motion.spin).truncatingRemainder(dividingBy: 360))
        if motion.turn.count == 2 { degrees += motion.turn[0] + (motion.turn[1] - motion.turn[0]) * amount }
        degrees += change?.turn ?? 0
        let size = motion.grow.count == 2 ? motion.grow[0] + (motion.grow[1] - motion.grow[0]) * amount : 1
        cg.translateBy(x: rect.midX, y: rect.midY)
        if degrees != 0 { cg.rotate(by: degrees * .pi / 180) }
        cg.scaleBy(x: size, y: -size)
        cg.interpolationQuality = motion.sharp ? .none : .high
        let area = R(-rect.width / 2, -rect.height / 2, rect.width, rect.height)
        guard tint, let ink else {
            cg.draw(picture, in: area)
            return
        }
        cg.beginTransparencyLayer(in: area, auxiliaryInfo: nil)
        cg.draw(picture, in: area)
        cg.setBlendMode(.sourceIn)
        cg.setFillColor(ink.cgColor)
        cg.fill(area)
        cg.endTransparencyLayer()
    }

    private func picture(_ index: Int, fitting target: NSSize) -> NSImage? {
        guard let source else { return image }
        func fit(_ image: CGImage) -> NSImage {
            let small = motion.sharp ? image : image.shrunk(to: target)
            return NSImage(cgImage: small, size: pixels)
        }
        if motion.frames > 1 {
            sheet = sheet ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
            let offset = CGFloat(index)
            return sheet?.cropping(
                to: R(
                    motion.horizontal ? offset * pixels.width : 0,
                    motion.horizontal ? 0 : offset * pixels.height, pixels.width, pixels.height)
            ).map(fit)
        }
        return CGImageSourceCreateImageAtIndex(source, index, nil).map(fit)
    }

    private func compose(_ size: NSSize, _ width: Int, _ height: Int, _ index: Int) -> CGImage? {
        let isPlain = !tile && slice.isEmpty
        guard !tile || size.width / units.width * size.height / units.height < 100_000 else { return nil }
        var across = isPlain ? CGFloat(width) : units.width * CGFloat(width) / size.width
        var down = isPlain ? CGFloat(height) : units.height * CGFloat(height) / size.height
        if isPlain, isFilled {
            let zoom = max(across / pixels.width, down / pixels.height)
            (across, down) = (pixels.width * zoom, pixels.height * zoom)
        }
        guard let image = picture(index, fitting: NSSize(width: across, height: down)),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let sx = CGFloat(width) / size.width
        let sy = CGFloat(height) / size.height
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current?.imageInterpolation = motion.sharp ? .none : .high
        // The frames of an SVG share one drawing. The first is at the top.
        let part: R =
            source != nil || motion.frames == 1
            ? .zero
            : R(
                motion.horizontal ? CGFloat(index) * pixels.width : 0,
                motion.horizontal ? 0 : CGFloat(motion.frames - 1 - index) * pixels.height, pixels.width,
                pixels.height)
        func paint(_ target: R) {
            image.draw(in: target, from: part, operation: .sourceOver, fraction: 1)
        }
        if tile {
            for y in stride(from: size.height - units.height, to: -units.height, by: -units.height) {
                for x in stride(from: CGFloat.zero, to: size.width, by: units.width) {
                    paint(R(x * sx, y * sy, units.width * sx, units.height * sy))
                }
            }
        } else if slice.isEmpty {
            paint(R((CGFloat(width) - across) / 2, (CGFloat(height) - down) / 2, across, down))
        } else {
            // Edges are ordered top, right, bottom, left. The context's origin is at the bottom.
            func spans(
                _ low: CGFloat, _ high: CGFloat, _ source: CGFloat, _ target: CGFloat, _ scale: CGFloat
            )
                -> [(ClosedRange<CGFloat>, ClosedRange<CGFloat>)]
            {
                let fit = min(1, target / max(1, low + high))
                let a = (low * fit * scale).rounded()
                let b = max(a, ((target - high * fit) * scale).rounded())
                // Dividing by the scale can round the edges past each other.
                let inner = max(low, source - high)
                return [
                    (0...low, 0...a), (low...inner, a...b),
                    (inner...max(inner, source), b...max(b, (target * scale).rounded())),
                ].filter { $0.0.upperBound > $0.0.lowerBound && $0.1.upperBound > $0.1.lowerBound }
            }
            for (fromX, toX) in spans(slice[3], slice[1], units.width, size.width, sx) {
                for (fromY, toY) in spans(slice[2], slice[0], units.height, size.height, sy) {
                    let kx = (toX.upperBound - toX.lowerBound) / (fromX.upperBound - fromX.lowerBound)
                    let ky = (toY.upperBound - toY.lowerBound) / (fromY.upperBound - fromY.lowerBound)
                    context.saveGState()
                    context.clip(
                        to: R(
                            toX.lowerBound, toY.lowerBound, toX.upperBound - toX.lowerBound,
                            toY.upperBound - toY.lowerBound))
                    paint(
                        R(
                            toX.lowerBound - fromX.lowerBound * kx, toY.lowerBound - fromY.lowerBound * ky,
                            units.width * kx, units.height * ky))
                    context.restoreGState()
                }
            }
        }
        return context.makeImage()
    }
}

extension CGContext {
    // In a window the ctm leaves out the scale of a Retina display. This has it everywhere.
    var deviceMatrix: CGAffineTransform { userSpaceToDeviceSpaceTransform }

    // Moves the edges of a rectangle onto whole device pixels.
    func snapped(_ rect: R) -> R {
        let matrix = deviceMatrix
        guard matrix.b == 0, matrix.c == 0, matrix.a != 0, matrix.d != 0 else { return rect }
        let r = rect.applying(matrix)
        let (x, y) = (r.minX.rounded(), r.minY.rounded())
        return R(x, y, max(1, r.maxX.rounded() - x), max(1, r.maxY.rounded() - y)).applying(matrix.inverted())
    }
}

extension CGImage {
    // Core Graphics spreads each edge over several pixels when it shrinks an image. Averaging the
    // area under each new pixel keeps an edge sharp wherever the two grids meet.
    func shrunk(to size: NSSize) -> CGImage {
        let toWidth = Int(min(CGFloat(width), max(1, size.width.rounded())))
        let toHeight = Int(min(CGFloat(height), max(1, size.height.rounded())))
        func context(_ width: Int, _ height: Int) -> CGContext? {
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard (toWidth, toHeight) != (width, height), let from = context(width, height),
            let to = context(toWidth, toHeight)
        else { return self }
        from.draw(self, in: R(0, 0, CGFloat(width), CGFloat(height)))
        func spans(_ from: Int, _ to: Int) -> [[(Int, Float)]] {
            (0..<to).map { i in
                let (start, end) = (i * from, (i + 1) * from)
                return (start / to...(end - 1) / to).map { j in
                    (j, Float(min(end, (j + 1) * to) - max(start, j * to)) / Float(from))
                }
            }
        }
        let columns = spans(width, toWidth)
        let rows = spans(height, toHeight)
        let input = from.data!.assumingMemoryBound(to: UInt8.self)
        let output = to.data!.assumingMemoryBound(to: UInt8.self)
        for (y, row) in rows.enumerated() {
            for (x, column) in columns.enumerated() {
                var sum = SIMD4<Float>(repeating: 0.5)
                for (fromY, down) in row {
                    for (fromX, across) in column {
                        let p = input + (fromY * width + fromX) * 4
                        sum += SIMD4(Float(p[0]), Float(p[1]), Float(p[2]), Float(p[3])) * (down * across)
                    }
                }
                let p = output + (y * toWidth + x) * 4
                for c in 0..<4 { p[c] = UInt8(min(255, sum[c])) }
            }
        }
        return to.makeImage() ?? self
    }
}

extension SkinArt {
    // Every name a skin can use, with the controls that accept their own artwork.
    static let names: [String: [String]] = [
        "player": [], "shelf": [], "hood": [], "windowshade": ["player", "playlist"],
        "window": ["playlist", "library", "video", "visualizer", "dialog", "notification"], "drawer": [],
        "drawerPanel": [],
        "titlebar": ["player", "playlist", "library", "video", "dialog"], "menubar": [],
        "display": [], "list": ["player", "playlist", "library", "sidebar", "browser", "dialog"], "casing": [], "tab": ["equalizer", "options", "themes"],
        "miniDisplay": ["search", "field", "footer", "fade", "scaling", "windowshade"],
        "flap": ["video", "config"],
        "frame": ["player", "playlist", "library", "video", "visualizer", "dialog"],
        "menu": [], "menuItem": [], "menuRow": [], "menuLine": [], "menuCheck": [], "menuArrow": [],
        "menuTitle": ["file", "play", "options", "view", "help", "playlist", "sort"],
        "transport": ["previous", "play", "pause", "stop", "playPause", "next"],
        "key": [
            "mute", "video", "config", "eq", "autoEQ", "presets", "crossfade", "fadeDown", "fadeUp", "back",
            "forward", "top", "ticker", "hotkeys", "time", "themePrevious", "themeNext", "search",
        ],
        "panelKey": ["repeat", "shuffle", "themeSwitch"],
        "cap": [
            "open", "playlist", "library", "add", "remove", "select", "misc", "manage", "libraryMenu", "play",
            "pause", "enqueue", "bookmark", "edit", "reload", "filter", "accept", "cancel", "go", "parent",
            "home",
            "newFolder", "normalVideo", "doubleVideo", "external", "fullscreen", "find", "rule", "link",
            "scale0", "scale1", "scale2", "scale3",
        ],
        "windowKey": ["menu", "minimize", "shade", "close"],
        "scrollKey": ["up", "down", "left", "right", "thumb", "thumbAcross"], "scrollTrack": [],
        "thumb": ["seek", "volume", "balance", "band"], "groove": ["seek", "volume", "balance", "band"],
        "lamp": [], "logo": [], "socket": [], "capSocket": [], "tray": [], "trim": [], "dimple": [],
        "icon": icons,
        "label": [
            "video", "config", "top", "ticker", "hotkeys", "time", "themes", "empty", "search", "field",
            "details", "status", "message", "column", "title", "artist", "album",
        ],
        "row": SkinRow.Kind.allCases.map(\.rawValue), "dropLine": [], "listFrame": [], "treeLine": [],
        "header": ["library", "browser", "dialog"], "headerCell": ["library", "dialog"],
        "star": [], "cover": ["empty"], "details": [], "grip": [], "popup": [], "searchLip": [],
        "segment": ["songs", "videos"], "segmentLine": [], "screen": [], "visualizer": [], "spectrum": [],
        "spectrumGrid": [], "title": [], "clock": [], "status": ["playing", "paused", "stopped", "loading"],
        "badge": ["kbps", "khz", "channels", "eq", "repeat", "shuffle"], "equalizer": [], "themesPanel": [],
        "curve": [],
    ]
    private static let icons = [
        "previous", "play", "pause", "stop", "next", "mute", "repeat", "repeatOne", "shuffle", "back",
        "forward", "open", "playlist", "library", "video", "config", "up", "down", "left", "right", "thumb",
        "menu", "minimize", "shade", "close", "crossfade", "fadeDown", "fadeUp", "themePrevious", "themeNext",
        "top", "ticker", "hotkeys", "time", "add", "remove", "select", "misc", "manage", "libraryMenu",
        "enqueue", "bookmark", "edit", "reload", "filter", "accept", "cancel", "go", "parent", "home",
        "newFolder", "normalVideo", "doubleVideo", "fullscreen", "external", "search", "clear", "added",
        "fold", "unfold", "folder", "file", "sortUp", "sortDown", "menuButton", "clip",
    ]
    static let states = ["pressed", "on", "disabled", "selected", "playing", "hover", "alternate"]
    // A skin names these parts itself.
    static let custom = ["picture", "button", "menuIcon"]
    static func isID(_ text: Substring) -> Bool {
        text.count <= 60 && text.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil
    }
    static func recognizes(_ name: String) -> Bool {
        let pieces = name.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        if pieces.count == 2 && !states.contains(String(pieces[1])) { return false }
        let path = pieces[0].split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        if custom.contains(String(path[0])) { return path.count == 1 || isID(path[1]) }
        guard let own = names[String(path[0])] else { return false }
        return path.count == 1 || own.contains(String(path[1]))
    }
    // The skin's name for a control, from the command it runs.
    static func part(_ id: String) -> String? {
        if id.hasPrefix("button.") || id.hasPrefix("canvas.") { return id }
        if let name = controls[id] { return name }
        return id.hasPrefix("band") ? "equalizer" : nil
    }
    private static let controls: [String: String] = {
        var names = Dictionary(uniqueKeysWithValues: SkinLayout.controls.map { ($0.value, $0.key) })
        for footers in SkinLayout.footers.values {
            for (name, footer) in footers where names[footer.id] == nil { names[footer.id] = name }
        }
        for name in ["seek", "volume", "balance"] { names[name] = name }
        for family in ["key", "cap", "panelKey", "scrollKey"] {
            for id in SkinArt.names[family]! where names[id] == nil { names[id] = family + "." + id }
        }
        names["cancel"] = "windowKey.close"
        return names
    }()
    // Controls keep their command names in code. Skins use the words people see.
    static func alias(_ id: String) -> String {
        [
            "cross": "crossfade", "Add": "add", "Rem": "remove", "Sel": "select", "Misc": "misc",
            "Manage": "manage",
            "playSelection": "play", "secondary": "cancel", "pl": "playlist", "ml": "library",
            "system": "menu", "hthumb": "thumb",
        ][id] ?? (id.hasPrefix("Smart:") || id == "any" ? "rule" : id.hasPrefix("link:") ? "link" : id)
    }
}

