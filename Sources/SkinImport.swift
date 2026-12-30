import AppKit
import Compression
import ImageIO
import simd

// Reads a zip in memory, so nothing in a skin can choose where a file is written.
struct SkinArchive {
    static let limit = 128 << 20
    private let data: Data
    private var entries = [String: (method: Int, packed: Int, size: Int, offset: Int)]()
    private(set) var names: [String] = []

    init(_ url: URL) throws {
        let damaged = SkinError("The skin file is damaged or incomplete")
        guard url.isRegularFile, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= Self.limit else {
            throw SkinError("The skin file is larger than 128 MB")
        }
        data = Data(try Data(contentsOf: url))
        guard data.count > 22,
            let end = stride(from: data.count - 22, through: max(0, data.count - 22 - 65535), by: -1).first(
                where: { number($0, 4) == 0x0605_4b50 })
        else { throw damaged }
        var at = number(end + 16, 4)
        for _ in 0..<number(end + 10, 2) {
            guard at + 46 <= data.count, number(at, 4) == 0x0201_4b50 else { throw damaged }
            let length = number(at + 28, 2)
            guard at + 46 + length <= data.count else { throw damaged }
            let raw = data.subdata(in: at + 46..<at + 46 + length)
            let name = String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .isoLatin1) ?? ""
            let path = name.replacingOccurrences(of: "\\", with: "/")
            names.append(path)
            entries[path] = (
                number(at + 10, 2), number(at + 20, 4), number(at + 24, 4), number(at + 42, 4)
            )
            at += 46 + length + number(at + 30, 2) + number(at + 32, 2)
        }
    }
    private func number(_ at: Int, _ count: Int) -> Int {
        guard at >= 0, at + count <= data.count else { return 0 }
        return (0..<count).reduce(0) { $0 | Int(data[at + $1]) << (8 * $1) }
    }
    func read(_ name: String, limit: Int) throws -> Data {
        guard let entry = entries[name] else { throw SkinError(name + " is missing from the skin") }
        guard entry.size <= limit else { throw SkinError("The skin contains a file that is too large") }
        let start = entry.offset + 30 + number(entry.offset + 26, 2) + number(entry.offset + 28, 2)
        guard number(entry.offset, 4) == 0x0403_4b50, start + entry.packed <= data.count else {
            throw SkinError("The skin file is damaged or incomplete")
        }
        let packed = data.subdata(in: start..<start + entry.packed)
        if entry.method == 0 {
            guard entry.packed == entry.size else { throw SkinError("The skin file is damaged or incomplete") }
            return packed
        }
        guard entry.method == 8 else { throw SkinError("The skin uses an unknown kind of compression") }
        if entry.size == 0 { return Data() }
        guard !packed.isEmpty else { throw SkinError("The skin file is damaged or incomplete") }
        var result = Data(count: entry.size)
        let count = result.withUnsafeMutableBytes { target in
            packed.withUnsafeBytes { source in
                compression_decode_buffer(
                    target.bindMemory(to: UInt8.self).baseAddress!, entry.size,
                    source.bindMemory(to: UInt8.self).baseAddress!, packed.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard count == entry.size else { throw SkinError("The skin file is damaged or incomplete") }
        return result
    }

    func unpack(to folder: URL, progress: ((Double) -> Void)? = nil) throws -> SkinFile {
        let manifest = names.filter {
            ($0 == SkinFile.fileName || $0.hasSuffix("/" + SkinFile.fileName)) && !$0.hasPrefix("__MACOSX")
        }.min { $0.count < $1.count }
        guard let manifest else { throw SkinError("There is no skin.json in this file") }
        let root = manifest.dropLast(SkinFile.fileName.count)
        let data = try read(manifest, limit: 1 << 20)
        let skin = try SkinFile(data)
        try data.write(to: folder.appendingPathComponent(SkinFile.fileName))
        var remaining = Self.limit
        let files = skin.files
        for (i, file) in files.enumerated() {
            progress?(Double(i) / Double(files.count))
            let content = try read(root + file, limit: min(remaining, SkinFile.fileLimit))
            remaining -= content.count
            let target = folder.appendingPathComponent(file)
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: target)
        }
        return skin
    }
}

// Collects what an old skin holds and writes it as a normal skin folder that can be edited.
final class SkinBuilder {
    typealias Options = [String: Any]
    // The "@" reaches into the next cell, so the space comes from the last one.
    static let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ\"@\u{E000}\u{E001} "
    let folder: URL
    let scale: Double
    let density: Int
    var progress: ((Double) -> Void)?
    var colors = Options()
    var art = Options()
    var fonts = Options()
    private(set) var windows = [SkinWindow: Options]()
    private(set) var parts = [SkinWindow: Options]()
    private var written = [ObjectIdentifier: String]()
    private var images = [String: CGImage]()
    private var labels = [SkinLettering.Label]()
    private var outlines = [ObjectIdentifier: CGPath]()
    private var clear = [ObjectIdentifier: [Bool]]()
    static let pixelLimit = 128 << 20
    private var pixels = SkinBuilder.pixelLimit

    init(_ folder: URL, scale: Double, density: Int = 1) throws {
        self.folder = folder
        self.scale = scale
        self.density = density
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("images"), withIntermediateDirectories: true)
    }
    static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = info[kCGImagePropertyPixelWidth] as? Int,
            let height = info[kCGImagePropertyPixelHeight] as? Int, SkinFile.fits(width, height)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
    // Rectangles count from the top left, as they do in the old formats.
    static func compose(
        _ size: NSSize, density: Int = 1, _ body: (CGContext, (CGImage, R) -> Void) -> Void
    ) -> CGImage? {
        guard (1...16384).contains(size.width), (1...16384).contains(size.height) else { return nil }
        let (width, height) = (Int(size.width) * density, Int(size.height) * density)
        guard min(width, height) >= 1, SkinFile.fits(width, height),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .none
        context.scaleBy(x: CGFloat(density), y: CGFloat(density))
        body(context) { image, r in
            context.draw(image, in: R(r.minX, size.height - r.maxY, r.width, r.height))
        }
        return context.makeImage()
    }
    static func average(_ image: CGImage) -> String {
        let pixel = dot(image)
        let alpha = max(1, Int(pixel[3]))
        return hex(pixel.prefix(3).map { min(255, Int($0) * 255 / alpha) })
    }
    static func opacity(_ image: CGImage) -> CGFloat { CGFloat(dot(image)[3]) / 255 }
    private static func dot(_ image: CGImage) -> [UInt8] {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.draw(image, in: R(0, 0, 1, 1))
        return pixel
    }
    static func hex(_ values: [Int]) -> String {
        "#" + values.prefix(3).map { String(format: "%02X", min(255, max(0, $0))) }.joined()
    }

    func write(_ image: CGImage) throws -> String {
        if let name = written[ObjectIdentifier(image)] { return name }
        pixels -= image.width * image.height
        guard pixels >= 0 else { throw SkinError("The pictures in this skin are too large") }
        let name = "images/\(images.count + 1).png"
        images[name] = image
        written[ObjectIdentifier(image)] = name
        return name
    }
    func shape(_ image: CGImage, _ outline: CGPath) { outlines[ObjectIdentifier(image)] = outline }
    func hide(_ image: CGImage, _ pixels: [Bool]) { clear[ObjectIdentifier(image)] = pixels }
    func add(_ name: String, _ image: CGImage?, _ options: Options = [:]) throws {
        guard let image, art[name] == nil else { return }
        art[name] = [
            "image": try write(image), "scale": 1 / scale, "smooth": SkinEnhancer.isEnabled || density > 1,
        ].merging(options) { $1 }
    }
    func label(
        _ words: String, on names: [String], _ area: R, row: String? = nil, isTitle: Bool = false,
        isIcon: Bool = false
    ) {
        let files = names.compactMap { (art[$0] as? Options)?["image"] as? String }.filter {
            guard let image = images[$0] else { return false }
            return R(0, 0, CGFloat(image.width), CGFloat(image.height)).contains(area)
        }
        guard !files.isEmpty else { return }
        let words = words.split(separator: ",").map(String.init)
        labels.append(.init(words: words, files: files, area: area, row: row, isTitle: isTitle, isIcon: isIcon))
    }
    func open(_ window: SkinWindow, _ size: NSSize, _ options: Options = [:]) {
        windows[window] = ["size": [size.width, size.height], "scale": scale].merging(options) { $1 }
        parts[window] = [:]
    }
    func has(_ name: String, in window: SkinWindow) -> Bool { parts[window]?[name] != nil }
    func place(_ name: String, in window: SkinWindow, _ r: R, _ options: Options = [:]) {
        let layer = -90 + Double(parts[window]?.count ?? 0) * 0.2
        parts[window]?[name] = ["frame": [r.minX, r.minY, r.width, r.height], "layer": layer]
            .merging(options) { $1 }
    }
    func move(_ name: String, in window: SkinWindow, to r: R) {
        guard var part = parts[window]?[name] as? Options else { return }
        part["frame"] = [r.minX, r.minY, r.width, r.height]
        parts[window]?[name] = part
    }
    func raise(_ window: SkinWindow, _ test: (String) -> Bool) {
        for (name, value) in parts[window] ?? [:] where test(name) {
            guard var part = value as? Options, let layer = part["layer"] as? Double else { continue }
            part["layer"] = max(50, min(100, layer + 100))
            parts[window]?[name] = part
        }
    }
    // Keep only what is above the drawer, then make room for it.
    func resize(_ window: SkinWindow, height: CGFloat, drawer: CGFloat, width: CGFloat) {
        windows[window]?["size"] = [width, height]
        windows[window]?["drawer"] = drawer
        parts[window] = parts[window]?.compactMapValues { value in
            guard var part = value as? Options, var r = part["frame"] as? [CGFloat] else { return nil }
            let over = r[1] + r[3] - height
            guard over > 0.01 else { return part }
            guard over < 8, r[1] > over else { return nil }
            r[1] -= over
            part["frame"] = r
            return part
        }
    }
    func close(_ window: SkinWindow) {
        windows[window] = nil
        parts[window] = nil
    }

    static func contrast(_ a: String, _ b: String) -> CGFloat {
        let light = [a, b].map { NSColor(srgb: SkinFile.color($0) ?? 0).luminance + 0.05 }
        return light.max()! / light.min()!
    }
    // Some skins never gave lists a color that shows, or leaned on one Winamp filled in.
    private func fixColors() {
        for (ink, face) in [
            ("listText", "list"), ("listPlayingText", "list"), ("selectionText", "selection"),
            ("displayText", "display"),
        ] {
            guard let face = colors[face] as? String else { continue }
            if let text = colors[ink] as? String, Self.contrast(text, face) >= 2.2 { continue }
            colors[ink] = Self.contrast("#FFFFFF", face) > 4 ? "#FFFFFF" : "#000000"
        }
    }

    // Where a picture lies on a larger one, so both come out alike along its edges.
    private func backdrops() -> [String: (file: String, x: Int, y: Int)] {
        var result = [String: (file: String, x: Int, y: Int)]()
        for parts in parts.values {
            let pictures = parts.compactMap { name, value -> (file: String, frame: R)? in
                guard let r = (value as? Options)?["frame"] as? [CGFloat], name.hasPrefix("picture."),
                    let file = (art[name] as? Options)?["image"] as? String, let image = images[file],
                    image.width == Int(r[2]), image.height == Int(r[3]), r[3] > 60
                else { return nil }
                return (file, R(r[0], r[1], r[2], r[3]))
            }
            for (name, value) in parts {
                guard let r = (value as? Options)?["frame"] as? [CGFloat] else { continue }
                let frame = R(r[0], r[1], r[2], r[3])
                guard let under = pictures.first(where: { $0.frame.contains(frame) && $0.frame != frame }) else {
                    continue
                }
                for name in [name, "groove." + name] {
                    for state in ["", ":pressed", ":on"] {
                        guard let file = (art[name + state] as? Options)?["image"] as? String else { continue }
                        result[file] = (
                            under.file, Int(frame.minX - under.frame.minX), Int(frame.minY - under.frame.minY)
                        )
                    }
                }
            }
        }
        return result
    }

    // Frames and letters are cut apart first, so none leaks into the one beside it.
    private func enhance() throws {
        var cells = [String: NSSize]()
        var tiles = Set<String>()
        var letters = Set<String>()
        for case let options as Options in fonts.values {
            guard let file = options["image"] as? String, let cell = options["cell"] as? [NSNumber] else {
                continue
            }
            letters.insert(file)
            if cell.allSatisfy({ $0.doubleValue == $0.doubleValue.rounded() }) {
                cells[file] = NSSize(width: cell[0].intValue, height: cell[1].intValue)
            }
        }
        for case let options as Options in art.values {
            guard let file = options["image"] as? String else { continue }
            if options["tile"] as? Bool == true { tiles.insert(file) }
            guard let frames = options["frames"] as? Int, frames > 1, let image = images[file] else {
                continue
            }
            let across = options["direction"] as? String == "across"
            cells[file] = NSSize(
                width: max(1, image.width / (across ? frames : 1)),
                height: max(1, image.height / (across ? 1 : frames)))
        }
        // Redrawing takes hundreds of bytes for each old pixel, so the largest pictures stay as they are.
        var plain = Set<String>()
        var budget = 16_000_000
        for (file, image) in images.sorted(by: { $0.value.width * $0.value.height < $1.value.width * $1.value.height }) {
            let area = image.width * image.height
            let count =
                cells[file].map { max(1, image.width / Int($0.width)) * max(1, image.height / Int($0.height)) } ?? 1
            if area > 2_500_000 || area > budget || count > 4096 { plain.insert(file) } else { budget -= area }
        }
        let labelled = Set(labels.flatMap(\.files)).subtracting(plain)
        let (marks, isRendered) = SkinLettering.read(
            labels, images.filter { labelled.contains($0.key) }.mapValues { SkinPixels($0) })
        let backdrops = backdrops().filter { !plain.contains($0.key) && !plain.contains($0.value.file) }
        let border = 8
        var pictures = [String: SkinPixels]()
        for (file, image) in images where isRendered && !plain.contains(file) && (cells[file] == nil || backdrops[file] != nil) && !letters.contains(file) {
            var pixels = SkinPixels(image)
            for mark in marks[file] ?? [] { mark.erase(&pixels) }
            pictures[file] = pixels
        }
        let bolts = SkinBolts(pictures, backdrops: backdrops, frames: cells.mapValues { Int($0.height) })
        var factors = [String: Double]()
        for file in plain {
            guard let image = images[file] else { continue }
            var picture = SkinPixels(1, 1)
            let outline = outlines[ObjectIdentifier(image)], clear = clear[ObjectIdentifier(image)]
            if outline != nil || clear != nil {
                picture = SkinPixels(image)
                if let outline { picture.cut(outline, factor: 1) }
                if let clear { picture.hide(clear, factor: 1) }
            }
            guard let result = outline != nil || clear != nil ? picture.image : image,
                let data = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:]),
                data.count <= SkinFile.fileLimit
            else { throw SkinError("Couldn’t convert an image in the skin") }
            try data.write(to: folder.appendingPathComponent(file))
            factors[file] = 1
        }
        var rest = images.filter { !plain.contains($0.key) }.sorted { $0.value.width * $0.value.height < $1.value.width * $1.value.height }[...]
        let total = Double(rest.reduce(1) { $0 + $1.value.width * $1.value.height })
        var finished = 0.0
        while !rest.isEmpty {
            progress?(finished / total)
            var area = 0
            let group = rest.prefix {
                area += $0.value.width * $0.value.height
                return area < 1 << 18
            }
            let batch = group.isEmpty ? rest.prefix(1) : group
            rest = rest.dropFirst(batch.count)
            let files = Array(batch.map(\.key))
            var places = [(file: Int, x: Int, y: Int)]()
            var pieces = [SkinEnhancer.Piece]()
            for (i, (file, image)) in batch.enumerated() {
                var pixels = SkinPixels(image)
                for mark in marks[file] ?? [] { mark.erase(&pixels) }
                bolts?.erase(&pixels, file)
                let width = cells[file].map { Int($0.width) } ?? image.width
                let height = cells[file].map { Int($0.height) } ?? image.height
                let under = backdrops[file].flatMap { spot in
                    images[spot.file].map { image in
                        var pixels = SkinPixels(image)
                        bolts?.erase(&pixels, spot.file)
                        return (pixels: pixels, x: spot.x, y: spot.y)
                    }
                }
                for y in stride(from: 0, to: image.height, by: height) {
                    for x in stride(from: 0, to: image.width, by: width) {
                        places.append((i, x, y))
                        var piece = pixels.cropped(
                            x, y, min(width, image.width - x), min(height, image.height - y))
                        if let under { piece = piece.surrounded(by: under.pixels, under.x, under.y, border) }
                        pieces.append(
                            SkinEnhancer.Piece(
                                pixels: piece,
                                wraps: tiles.contains(file), letters: letters.contains(file)))
                    }
                }
            }
            var sheets = [SkinPixels?](repeating: nil, count: batch.count)
            for (place, part) in zip(places, SkinEnhancer.enlarge(pieces)) {
                let image = images[files[place.file]]!
                var part = part
                if backdrops[files[place.file]] != nil {
                    let edge = border * SkinEnhancer.factor
                    part = part.cropped(edge, edge, part.width - edge * 2, part.height - edge * 2)
                }
                let size = (image.width * SkinEnhancer.factor, image.height * SkinEnhancer.factor)
                if (part.width, part.height) == size {
                    sheets[place.file] = part
                    continue
                }
                if sheets[place.file] == nil { sheets[place.file] = SkinPixels(size.0, size.1) }
                sheets[place.file]!.paste(
                    part, place.x * SkinEnhancer.factor, place.y * SkinEnhancer.factor)
            }
            for (i, file) in files.enumerated() {
                for mark in marks[file] ?? [] { mark.draw(&sheets[i]!, factor: SkinEnhancer.factor) }
                bolts?.draw(&sheets[i]!, file, factor: SkinEnhancer.factor)
                if let outline = outlines[ObjectIdentifier(images[file]!)] {
                    sheets[i]!.cut(outline, factor: SkinEnhancer.factor)
                }
                if let clear = clear[ObjectIdentifier(images[file]!)] {
                    sheets[i]!.hide(clear, factor: SkinEnhancer.factor)
                }
            }
            var saved = [Result<Double, Error>?](repeating: nil, count: files.count)
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: files.count) { i in
                let result = Result { try save(sheets[i]!, files[i]) }
                lock.lock()
                saved[i] = result
                lock.unlock()
            }
            for (file, result) in zip(files, saved) { factors[file] = try result!.get() }
            finished += Double(batch.reduce(0) { $0 + $1.value.width * $1.value.height })
        }
        enlarge(by: factors)
    }
    private func enlarge(by factors: [String: Double]) {
        func enlarge(_ entries: inout Options, _ keys: [String]) {
            for (name, value) in entries {
                guard var options = value as? Options, let file = options["image"] as? String,
                    let factor = factors[file]
                else { continue }
                for key in keys {
                    if let number = options[key] as? NSNumber {
                        options[key] = number.doubleValue * factor
                    } else if let list = options[key] as? [NSNumber] {
                        options[key] = list.map { $0.doubleValue * factor }
                    } else if let list = options[key] as? [String: NSNumber] {
                        options[key] = list.mapValues { $0.doubleValue * factor }
                    }
                }
                entries[name] = options
            }
        }
        enlarge(&art, ["scale", "slice"])
        enlarge(&fonts, ["cell", "spacing", "widths"])
    }
    private func save(_ picture: SkinPixels, _ file: String) throws -> Double {
        var picture = picture
        var factor = SkinEnhancer.factor
        while true {
            if SkinFile.fits(picture.width, picture.height), let image = picture.image,
                let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
                data.count <= SkinFile.fileLimit
            {
                try data.write(to: folder.appendingPathComponent(file))
                return Double(factor)
            }
            guard factor > 1 else { throw SkinError("Couldn’t convert an image in the skin") }
            factor /= 2
            picture = picture.halved(2)
        }
    }

    func finish(_ name: String, author: String) throws {
        fixColors()
        if SkinEnhancer.isEnabled && density == 1 {
            try enhance()
        } else {
            let files = Array(images)
            var failed: Error?
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: files.count) { i in
                do {
                    guard
                        let data = NSBitmapImageRep(cgImage: files[i].value)
                            .representation(using: .png, properties: [:])
                    else { throw SkinError("Couldn’t convert an image in the skin") }
                    try data.write(to: folder.appendingPathComponent(files[i].key))
                } catch {
                    lock.lock()
                    failed = error
                    lock.unlock()
                }
            }
            if let failed { throw failed }
            enlarge(by: images.mapValues { _ in Double(density) })
        }
        var root: Options = [
            "format": 1, "name": String(name.prefix(60)), "author": author, "colors": colors, "art": art,
            "fonts": fonts,
        ]
        var others = Options()
        for (window, options) in windows {
            let layout = options.merging(["parts": parts[window] ?? [:]]) { $1 }
            if window == .player { root["layout"] = layout } else { others[window.rawValue] = layout }
        }
        root["windows"] = others
        guard JSONSerialization.isValidJSONObject(root) else { throw SkinError("The skin has a number that is not valid") }
        let data = try JSONSerialization.data(
            withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: folder.appendingPathComponent(SkinFile.fileName))
    }
}

// Rebuilds a classic Winamp 2 skin. Its pictures always hold the same controls at the same places.
// A MacAmp .msz skin is the same with every picture several times larger.
struct ClassicSkin {
    static let largeType = "msz"
    private let files: [String: Data]
    private let out: SkinBuilder
    private var sheets = [String: CGImage]()
    private var regions = [String: CGPath]()
    private var outlines = [String: CGPath]()

    init(_ archive: SkinArchive, to folder: URL, isLarge: Bool = false, progress: ((Double) -> Void)? = nil)
        throws
    {
        var files = [String: Data]()
        var remaining = SkinArchive.limit
        for name in archive.names {
            let file = (name as NSString).lastPathComponent.lowercased()
            // Winamp unpacks everything into one folder, so the last of several files with one name wins.
            guard ["bmp", "png", "webp", "txt"].contains((file as NSString).pathExtension), !name.hasPrefix("__MACOSX")
            else { continue }
            let data = try archive.read(name, limit: min(remaining, SkinFile.fileLimit))
            remaining -= data.count
            files[file] = data
        }
        self.files = files
        var pixels = SkinBuilder.pixelLimit
        for (file, data) in files where !file.hasSuffix(".txt") {
            guard let sheet = SkinBuilder.decode(data) else { continue }
            pixels -= sheet.width * sheet.height
            guard pixels >= 0 else { throw SkinError("The pictures in this skin are too large") }
            // Every cut of a picture that is still packed would unpack all of it again.
            sheets[(file as NSString).deletingPathExtension] =
                isLarge
                ? SkinBuilder.compose(NSSize(width: sheet.width, height: sheet.height)) { _, draw in
                    draw(sheet, R(0, 0, CGFloat(sheet.width), CGFloat(sheet.height)))
                } : sheet
        }
        guard let main = sheets["main"] else { throw SkinError("This is not a classic Winamp skin") }
        let density = isLarge ? main.width / 275 : 1
        guard !isLarge || ((2...8).contains(density) && (main.width, main.height) == (275 * density, 116 * density))
        else { throw SkinError("This is not a MacAmp HD skin") }
        // One old pixel is three pixels of a Retina display at 100%.
        out = try SkinBuilder(folder, scale: 1.5, density: density)
        out.progress = progress
        readRegions()
        if density == 1 { clearClock() }
    }

    func convert(_ name: String) throws {
        try readColors()
        try readFonts()
        try main()
        try shade()
        try playlist()
        try frames()
        labels()
        try out.finish(name, author: "")
    }

    private func text(_ file: String) -> String {
        files[file].map { String(data: $0, encoding: .utf8) ?? String(decoding: $0, as: UTF8.self) } ?? ""
    }
    private mutating func readRegions() {
        var section = ""
        var counts = [String: [Int]]()
        var points = [String: [Double]]()
        for line in text("region.txt").split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(";") { continue }
            if line.hasPrefix("[") {
                section = line.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")).lowercased()
            } else if let equals = line.firstIndex(of: "=") {
                let numbers = line[line.index(after: equals)...].split { !"-.0123456789".contains($0) }
                let key = line[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
                if key == "numpoints" && counts[section] == nil {
                    counts[section] = numbers.compactMap { Int($0) }
                }
                if key == "pointlist" && points[section] == nil {
                    points[section] = numbers.compactMap { Double($0) }
                }
            }
        }
        for section in ["normal", "windowshade", "equalizer", "equalizerws"] {
            guard let counts = counts[section], let list = points[section], list.count <= 20_000,
                list.allSatisfy({ abs($0) <= 10_000 })
            else { continue }
            let path = CGMutablePath()
            var at = 0
            for count in counts where count > 2 && count < 10_000 && at + count * 2 <= list.count {
                path.addLines(between: (0..<count).map { P(x: list[at + $0 * 2], y: list[at + $0 * 2 + 1]) })
                path.closeSubpath()
                at += count * 2
            }
            if !path.isEmpty {
                regions[section] = path
                outlines[section] = SkinOutline.smooth(path)
            }
        }
    }
    // Cut one picture from a sheet. A place in the window also cuts it to the window's outline.
    private func sprite(
        _ sheet: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, at place: P? = nil,
        region: String = "normal"
    ) -> CGImage? {
        guard let part = crop(sheet, R(x, y, width, height)), part.width > 0, part.height > 0 else { return nil }
        let mask = place == nil ? nil : regions[region]
        if mask == nil && part.width == Int(width) * out.density && part.height == Int(height) * out.density {
            return part
        }
        func move(_ path: CGPath) -> CGPath {
            var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -place!.x, ty: height + place!.y)
            return path.copy(using: &flip)!
        }
        let smooth = mask == nil ? nil : outlines[region]
        let outline = (out.density > 1 ? smooth : mask).map(move)
        let image = compose(NSSize(width: width, height: height)) { context, draw in
            if let outline {
                context.setShouldAntialias(out.density > 1)
                context.addPath(outline)
                context.clip()
            }
            draw(part, R(origin: .zero, size: extent(part)))
        }
        if let image, let smooth, out.density == 1 { out.shape(image, move(smooth)) }
        return image
    }
    private func compose(_ size: NSSize, _ body: (CGContext, (CGImage, R) -> Void) -> Void) -> CGImage? {
        SkinBuilder.compose(size, density: out.density, body)
    }
    private func crop(_ sheet: String, _ r: R) -> CGImage? {
        let density = CGFloat(out.density)
        return sheets[sheet]?.cropping(
            to: R(r.minX * density, r.minY * density, r.width * density, r.height * density))
    }
    private func extent(_ image: CGImage) -> NSSize {
        NSSize(width: image.width / out.density, height: image.height / out.density)
    }
    private func column(_ count: Int, _ width: CGFloat, _ height: CGFloat, _ cell: (Int) -> CGImage?)
        -> CGImage?
    {
        guard cell(0) != nil else { return nil }
        return compose(NSSize(width: width, height: height * CGFloat(count))) { _, draw in
            for i in 0..<count {
                if let image = cell(i) { draw(image, R(0, CGFloat(i) * height, width, height)) }
            }
        }
    }

    private func picture(
        _ id: String, _ window: SkinWindow, _ image: CGImage?, _ r: R, _ options: [String: Any] = [:],
        tile: Bool = false
    ) throws {
        guard let image else { return }
        try out.add("picture." + id, image, tile ? ["tile": true] : [:])
        out.place("picture." + id, in: window, r, options)
    }
    private func handle(_ name: String, _ image: CGImage?) throws {
        if let image, out.density == 1, let outline = SkinOutline.handle(SkinPixels(image)) {
            out.shape(image, outline)
        }
        try out.add("thumb." + name, image)
    }
    private func button(
        _ id: String, _ window: SkinWindow, _ action: String, _ r: R, _ images: [CGImage?] = [],
        on: String? = nil, _ options: [String: Any] = [:]
    ) throws {
        let name = "button." + id
        for (image, state) in zip(images, ["", ":pressed", ":on"]) { try out.add(name + state, image) }
        out.place(
            name, in: window, r,
            ["action": action].merging(on.map { ["on": $0] } ?? [:]) { $1 }.merging(options) { $1 })
    }

    private func readColors() throws {
        let main = sheets["main"]!
        out.colors["case"] = SkinBuilder.average(main)
        var entries = [String: String]()
        for line in text("pledit.txt").split(whereSeparator: \.isNewline) {
            let pair = line.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard pair.count == 2 else { continue }
            let hex = pair[1].filter(\.isHexDigit)
            if hex.count >= 6 { entries[pair[0].lowercased()] = "#" + hex.prefix(6) }
        }
        out.colors["list"] = entries["normalbg"] ?? "#000000"
        out.colors["listText"] = entries["normal"] ?? "#00FF00"
        out.colors["listPlayingText"] = entries["current"] ?? "#FFFFFF"
        out.colors["selection"] = entries["selectedbg"] ?? "#0000C6"
        out.colors["selectionText"] = entries["normal"] ?? "#00FF00"
        out.colors["display"] = entries["normalbg"] ?? "#000000"
        out.colors["displayText"] = entries["normal"] ?? "#00FF00"
        out.colors["lamp"] = entries["normal"] ?? "#00FF00"
        let bars = text("viscolor.txt").split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let numbers = line.prefix { $0 != "/" }.split { !$0.isNumber }.compactMap { Int($0) }
            return numbers.count >= 3 ? SkinBuilder.hex(numbers) : nil
        }
        if bars.count >= 18 { out.colors["spectrum"] = Array(bars[2...17]) }
    }

    // The digits of the clock have fixed places, counted from the left of the main window.
    private static let clockDigits = [48, 60, 78, 90]
    private var digitSheet: String { sheets["nums_ex"] != nil ? "nums_ex" : "numbers" }

    private static func isSame(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> Bool { simd_abs(a - b).max() < 0.08 }
    // Some skins have 00:00 painted under the clock, which shows around the digits above it.
    private mutating func clearClock() {
        guard let zero = sprite(digitSheet, 0, 0, 9, 13), let blank = sprite(digitSheet, 90, 0, 9, 13) else {
            return
        }
        let (ink, empty) = (SkinPixels(zero).colors, SkinPixels(blank).colors)
        guard !zip(ink, empty).allSatisfy(Self.isSame) else { return }
        for x in Self.clockDigits.map({ CGFloat($0) }) {
            guard let main = sheets["main"], let under = sprite("main", x, 26, 9, 13) else { return }
            let matches = zip(ink, SkinPixels(under).colors).filter(Self.isSame).count
            guard matches * 10 >= ink.count * 9 else { continue }
            let size = NSSize(width: main.width, height: main.height)
            sheets["main"] = SkinBuilder.compose(size) { _, draw in
                draw(main, R(origin: .zero, size: size))
                draw(blank, R(x, 26, 9, 13))
            }
        }
    }
    // Where a digit repeats what the window already shows below it, the window can show through.
    private func hideDisplay(_ digits: CGImage) {
        guard let main = sheets["main"], main.width >= 99, main.height >= 39 else { return }
        let under = SkinPixels(main)
        let picture = SkinPixels(digits)
        let (above, below) = (picture.colors, under.colors)
        let (width, height) = (picture.width, picture.height)
        let isPlain = above.indices.map { i in
            Self.clockDigits.allSatisfy { Self.isSame(above[i], below[(26 + i / width) * under.width + $0 + i % width % 9]) }
        }
        out.hide(
            digits,
            isPlain.indices.map { i in
                let (x, y) = (i % width, i / width)
                let cell = x / 9 * 9
                return (max(0, y - 1)...min(height - 1, y + 1)).allSatisfy { row in
                    (max(cell, x - 1)...min(cell + 8, x + 1)).allSatisfy { isPlain[row * width + $0] }
                }
            })
    }

    private func readFonts() throws {
        if sheets["text"] != nil, let image = sprite("text", 0, 0, 155, 18) {
            out.fonts["pixel"] = [
                "image": try out.write(image), "cell": [5, 6], "height": 6 * out.scale,
                "characters": [
                    SkinBuilder.letters, "0123456789….:()-'!_+\\/[]^&%,=$#", "ÅÖÄ?*",
                ],
            ]
            out.fonts["title"] = out.fonts["pixel"]
        }
        let sheet = digitSheet
        guard sheets[sheet] != nil else { return }
        let image = compose(NSSize(width: 108, height: 13)) { _, draw in
            if let digits = sprite(sheet, 0, 0, 99, 13) { draw(digits, R(0, 0, 99, 13)) }
            if sheet == "nums_ex" {
                if let minus = sprite(sheet, 99, 0, 9, 13) { draw(minus, R(99, 0, 9, 13)) }
            } else if let minus = sprite(sheet, 20, 6, 5, 1) {
                draw(minus, R(101, 6, 5, 1))
            }
        }
        if let image, out.density == 1 { hideDisplay(image) }
        out.fonts["digits"] = [
            "image": try out.write(image!), "cell": [9, 13], "spacing": 3, "widths": [":": 3],
            "height": 13 * out.scale, "characters": ["0123456789 -"],
        ]
    }
    private var pixel: [String: Any] { out.fonts["pixel"] == nil ? [:] : ["font": "pixel"] }

    private func main() throws {
        let window = SkinWindow.player
        let size = R(0, 0, 275, 116)
        out.open(window, size.size, sheets["eqmain"] == nil ? [:] : ["drawer": 116])
        try picture("main", window, sprite("main", 0, 0, 275, 116, at: .zero), size)
        try picture(
            "title", window, sprite("titlebar", 27, 0, 275, 14, at: .zero), R(0, 0, 275, 14),
            ["when": "active"])
        try picture(
            "titleOff", window, sprite("titlebar", 27, 15, 275, 14, at: .zero), R(0, 0, 275, 14),
            ["when": "!active"])
        try picture("side", window, sprite("titlebar", 304, 0, 8, 43), R(10, 22, 8, 43))
        for (id, action, x, sx, sy) in [
            ("menu", "menu", 6.0, 0.0, 0.0), ("minimize", "minimize", 244, 9, 0),
            ("shade", "shade", 254, 0, 18),
            ("close", "close", 264, 18, 0),
        ] {
            let down = id == "shade" ? sprite("titlebar", 9, 18, 9, 9) : sprite("titlebar", sx, 9, 9, 9)
            try button(id, window, action, R(x, 3, 9, 9), [sprite("titlebar", sx, sy, 9, 9), down])
        }
        for (i, action) in ["menu", "onTop", "info", "shade", "visualization"].enumerated() where i != 3 {
            try button("side" + action, window, action, R(10, 24 + CGFloat(i) * 8, 8, 8))
        }
        for (id, action, x, width) in [
            ("previous", "previous", 0.0, 23.0), ("play", "play", 23, 23), ("pause", "pause", 46, 23),
            ("stop", "stop", 69, 23), ("next", "next", 92, 22),
        ] {
            try button(
                id, window, action, R(16 + x, 88, width, 18),
                [sprite("cbuttons", x, 0, width, 18), sprite("cbuttons", x, 18, width, 18)])
        }
        try button(
            "open", window, "open", R(136, 89, 22, 16),
            [sprite("cbuttons", 114, 0, 22, 16), sprite("cbuttons", 114, 16, 22, 16)])
        for (id, on, r, x, y, step) in [
            ("shuffle", "shuffle", R(164, 89, 47, 15), 28.0, 0.0, 15.0),
            ("repeat", "repeat", R(210, 89, 28, 15), 0, 0, 15),
        ] {
            try button(
                id, window, id, r,
                [0, step, step * 2].map { sprite("shufrep", x, y + $0, r.width, r.height) }, on: on)
        }
        for (id, action, x, sx) in [("eq", "drawer", 219.0, 0.0), ("playlist", "playlist", 242, 23)] {
            try button(
                id, window, action, R(x, 58, 23, 12),
                [
                    sprite("shufrep", sx, 61, 23, 12), sprite("shufrep", sx + 46, 61, 23, 12),
                    sprite("shufrep", sx, 73, 23, 12),
                ], on: action)
        }
        try button("about", window, "about", R(253, 91, 13, 15))
        for (id, frames, x, width, sx, follow) in [
            ("volume", "volume", 107.0, 68.0, 0.0, "volume"),
            ("balance", sheets["balance"] == nil ? "volume" : "balance", 177, 38, 9, "offcenter"),
        ] where sheets[frames] != nil {
            try out.add(
                "groove." + id, column(28, width, 13) { sprite(frames, sx, CGFloat($0) * 15, width, 13) },
                ["frames": 28, "follow": follow])
            try handle(id, sprite(frames, 15, 422, 14, 11))
            try handle(id + ":pressed", sprite(frames, 0, 422, 14, 11))
            if out.art["thumb." + id] == nil { out.art["thumb." + id] = "none" }
            out.place(id, in: window, R(x, 57, width, 13), ["thumb": [14, 11], "track": 13])
        }
        try out.add("groove.seek", sprite("posbar", 0, 0, 248, 10))
        try handle("seek", sprite("posbar", 248, 0, 29, 10))
        try handle("seek:pressed", sprite("posbar", 278, 0, 29, 10))
        out.place("seek", in: window, R(16, 72, 248, 10), ["thumb": [29, 10], "track": 10])
        for (id, x, sx, width) in [("mono", 212.0, 29.0, 27.0), ("stereo", 239, 0, 29)] {
            let r = R(x, 41, width, 12)
            try picture(id, window, sprite("monoster", sx, 0, width, 12), r, ["when": id])
            try picture(id + "Off", window, sprite("monoster", sx, 12, width, 12), r, ["when": "!" + id])
        }
        for (i, state) in ["playing", "paused", "stopped"].enumerated() {
            try picture(
                state, window, sprite("playpaus", CGFloat(i) * 9, 0, 9, 9), R(26, 28, 9, 9), ["when": state])
        }
        out.place(
            "clock", in: window, R(36, 26, 63, 13),
            out.fonts["digits"] == nil ? [:] : ["font": "digits", "align": "right"])
        out.place("title", in: window, R(111, 25, 154, 10), pixel.merging(["align": "left"]) { $1 })
        out.place(
            "text.kbps", in: window, R(111, 43, 15, 6),
            pixel.merging(["text": "{kbps}", "align": "right"]) { $1 })
        out.place(
            "text.khz", in: window, R(156, 43, 10, 6),
            pixel.merging(["text": "{khz}", "align": "right"]) { $1 })
        out.place("spectrum", in: window, R(24, 43, 76, 16))
        if sheets["eqmain"] != nil { try equalizer() }
    }

    private func equalizer() throws {
        let window = SkinWindow.player
        let y: CGFloat = 116
        func cut(_ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGImage? {
            sprite("eqmain", x, top, w, h)
        }
        try picture(
            "eq", window, sprite("eqmain", 0, 0, 275, 116, at: .zero, region: "equalizer"), R(0, y, 275, 116))
        for (id, top, when) in [("eqTitle", 134.0, "active"), ("eqTitleOff", 149, "!active")] {
            try picture(
                id, window, sprite("eqmain", 0, top, 275, 14, at: .zero, region: "equalizer"),
                R(0, y, 275, 14), ["when": when])
        }
        try button("eqClose", window, "drawer", R(264, y + 3, 9, 9), [cut(0, 116, 9, 9), cut(0, 125, 9, 9)])
        try button(
            "eqOn", window, "eq", R(14, y + 18, 26, 12),
            [cut(10, 119, 26, 12), cut(128, 119, 26, 12), cut(69, 119, 26, 12)], on: "eq")
        try button(
            "eqAuto", window, "autoEQ", R(40, y + 18, 32, 12),
            [cut(36, 119, 32, 12), cut(154, 119, 32, 12), cut(95, 119, 32, 12)], on: "autoEQ")
        try button(
            "eqPresets", window, "presets", R(217, y + 18, 44, 12),
            [cut(224, 164, 44, 12), cut(224, 176, 44, 12)])
        try out.add(
            "groove.band",
            column(28, 14, 63) { cut(13 + CGFloat($0 % 14) * 15, 164 + CGFloat($0 / 14) * 65, 14, 63) },
            ["frames": 28, "follow": "band"])
        // Winamp draws these one pixel in from the left of the slider. The clear column keeps them there.
        func grip(_ top: CGFloat) -> CGImage? {
            cut(0, top, 11, 11).flatMap { image in
                compose(NSSize(width: 12, height: 11)) { $1(image, R(0, 0, 11, 11)) }
            }
        }
        try handle("band", grip(164))
        try handle("band:pressed", grip(176))
        for i in 0...10 {
            let x: CGFloat = i == 0 ? 21 : 60 + CGFloat(i) * 18
            out.place("band.\(i)", in: window, R(x, y + 38, 14, 63), ["thumb": [12, 11], "track": 14])
        }
        if let graph = cut(0, 294, 113, 19) {
            try picture("eqGraph", window, graph, R(86, y + 17, 113, 19))
            let line = cut(115, 303, 1, 1).map(SkinBuilder.average) ?? "#FFFFFF"
            out.place("curve", in: window, R(86, y + 17, 113, 19), ["color": line])
        }
    }

    // Where Winamp's own skin has its lettering. Most skins keep it there.
    private func labels() {
        for (id, words, area) in [
            ("previous", "PREV,BACK,PREVIOUS,REW,RWD", R(3, 5, 15, 11)), ("play", "PLAY,START", R(3, 5, 15, 11)),
            ("pause", "PAUSE,HOLD,WAIT,PAUS", R(3, 5, 15, 11)), ("stop", "STOP", R(3, 5, 15, 11)),
            ("next", "NEXT,FWD,SKIP,FF", R(3, 5, 14, 11)), ("open", "OPEN,EJECT,LOAD,NEW,FILE", R(3, 4, 15, 10)),
            ("repeat", "REPEAT,REP,LOOP,RPT", R(6, 4, 17, 10)),
            ("shuffle", "SHUFFLE,SHUF,RANDOM,RAND", R(12, 4, 17, 10)), ("eq", "EQ", R(6, 0, 13, 6)),
            ("playlist", "PL", R(6, 0, 13, 6)), ("eqOn", "ON,PWR,POWER,EQ", R(10, 2, 15, 8)),
            ("eqAuto", "AUTO", R(17, 2, 15, 8)), ("eqPresets", "PRESET,PRESETS", R(11, 2, 23, 8)),
        ] { out.label(words, on: ["", ":pressed", ":on"].map { "button.\(id)\($0)" }, area) }
        out.label("KBPS,RATE,BITRATE,KB/S,kbps", on: ["picture.main"], R(128, 41, 20, 11))
        out.label("KHZ,FREQUENCY,FREQ,kHz", on: ["picture.main"], R(168, 41, 36, 11))
        out.label("NASA", on: ["picture.main"], R(243, 94, 19, 9))
        out.label("PREAMP,PRE-AMP,PRE AMP", on: ["picture.eq"], R(15, 103, 28, 6))
        for (y, words) in [(45.0, "20,+20,12,+12"), (70, "0"), (96, "20,-20,12,-12")] {
            out.label(words, on: ["picture.eq"], R(51, y, 12, y == 96 ? 5 : 6))
        }
        for (i, name) in ["60,70", "170,180", "310,320", "600,610"].enumerated() {
            out.label(name, on: ["picture.eq"], R(83 + CGFloat(i) * 18, 103, 19, 6))
        }
        for (i, name) in ["1", "3", "6", "12", "14", "16"].enumerated() {
            out.label(
                "\(name)K,\(name)k,\(name) k,\(name) K", on: ["picture.eq"],
                R(155 + CGFloat(i) * 18, 103, 19, 6), row: "bands")
        }
        for (i, words) in ["ADD", "REM,SUB,DEL", "SEL", "MISC,OPT,OPTS"].enumerated() {
            out.label(words, on: ["picture.playlistBottomLeft"], R([16, 45, 74, 102][i], 12, 15, 10))
        }
        out.label("LIST,LST,LOAD", on: ["picture.playlistBottomRight"], R(110, 13, 14, 9))
        for (i, icon) in ["⏮", "▶", "⏸", "⏹", "⏭", "⏏,▲"].enumerated() {
            out.label(icon, on: ["picture.playlistBottomRight"], R(6 + CGFloat(i) * 9, 27, 9, 4), isIcon: true)
        }
        for (id, x, width) in [("title", 60.0, 155.0), ("eqTitle", 60, 155), ("playlistName", 0, 100)] {
            out.label(
                "WINAMP,EQUALIZER,WINAMP EQUALIZER,WINAMP PLAYLIST,PLAYLIST,PLAYLIST EDITOR",
                on: ["picture." + id, "picture.\(id)Off"], R(x, 0, width, 14), isTitle: true)
        }
    }

    private func shade() throws {
        let window = SkinWindow.windowshade
        guard let on = sprite("titlebar", 27, 29, 275, 14, at: .zero, region: "windowshade") else { return }
        let bar = R(0, 0, 275, 14)
        out.open(window, bar.size)
        try picture("shadeOn", window, on, bar, ["when": "active"])
        try picture(
            "shadeOff", window, sprite("titlebar", 27, 42, 275, 14, at: .zero, region: "windowshade"), bar,
            ["when": "!active"])
        try button("menu", window, "menu", R(6, 3, 9, 9))
        try button("minimize", window, "minimize", R(244, 3, 9, 9))
        try button(
            "unshade", window, "shade", R(254, 3, 9, 9),
            [sprite("titlebar", 0, 27, 9, 9), sprite("titlebar", 9, 27, 9, 9)])
        try button("close", window, "close", R(264, 3, 9, 9))
        for (action, x, width) in [
            ("previous", 169.0, 8.0), ("play", 177, 10), ("pause", 187, 10), ("stop", 197, 9),
            ("next", 206, 9),
            ("open", 216, 9),
        ] { try button("small" + action, window, action, R(x, 4, width, 7)) }
        out.place("spectrum", in: window, R(79, 5, 38, 5))
        out.place(
            "text.time", in: window, R(127, 4, 30, 6),
            pixel.merging(["text": "{elapsed}", "align": "right"]) { $1 })
        out.place("seek", in: window, R(226, 4, 17, 7), ["thumb": [3, 7], "track": 7])
    }

    private func edges(_ window: SkinWindow, _ size: NSSize, _ pieces: [(String, CGImage?, R, String, Bool)])
        throws
    {
        for (id, image, r, anchor, tile) in pieces {
            let words = anchor.split(separator: "|").map(String.init)
            var options: [String: Any] = ["anchor": words[0]]
            if words.count > 1 { options["when"] = words[1] }
            try picture(window.rawValue + id, window, image, r, options, tile: tile)
        }
    }

    private func playlist() throws {
        guard sheets["pledit"] != nil else { return }
        let window = SkinWindow.playlist
        let w: CGFloat = 275
        let h: CGFloat = 232
        out.open(window, NSSize(width: w, height: h), ["resize": "both", "min": [275, 116]])
        func cut(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGImage? {
            sprite("pledit", x, y, width, height)
        }
        var pieces: [(String, CGImage?, R, String, Bool)] = []
        for (suffix, y, when) in [("", 0.0, "active"), ("Off", 21, "!active")] {
            pieces += [
                ("Top" + suffix, cut(127, y, 25, 20), R(25, 0, w - 50, 20), "left right top|" + when, true),
                (
                    "Name" + suffix, cut(26, y, 100, 20), R((w - 100) / 2, 0, 100, 20), "center top|" + when,
                    false
                ),
                ("TopLeft" + suffix, cut(0, y, 25, 20), R(0, 0, 25, 20), "left top|" + when, false),
                ("TopRight" + suffix, cut(153, y, 25, 20), R(w - 25, 0, 25, 20), "right top|" + when, false),
            ]
        }
        pieces += [
            ("Left", cut(0, 42, 12, 29), R(0, 20, 12, h - 58), "left top bottom", true),
            ("Right", cut(31, 42, 20, 29), R(w - 20, 20, 20, h - 58), "right top bottom", true),
            ("Bottom", cut(179, 0, 25, 38), R(125, h - 38, w - 250, 38), "left right bottom", true),
            ("BottomLeft", cut(0, 72, 125, 38), R(0, h - 38, 125, 38), "left bottom", false),
            ("BottomRight", cut(126, 72, 150, 38), R(w - 150, h - 38, 150, 38), "right bottom", false),
        ]
        try edges(window, NSSize(width: w, height: h), pieces)
        let handle = compose(NSSize(width: 13, height: 18)) { _, draw in
            if let image = cut(52, 53, 8, 18) { draw(image, R(5, 0, 8, 18)) }
        }
        let held = compose(NSSize(width: 13, height: 18)) { _, draw in
            if let image = cut(61, 53, 8, 18) { draw(image, R(5, 0, 8, 18)) }
        }
        out.art["scrollTrack"] = "none"
        for (state, image) in [("", handle), (":pressed", held)] {
            try out.add("scrollKey.thumb" + state, image, ["whole": true])
            guard sheets["genex"] == nil, let image else { continue }
            let lying = compose(NSSize(width: 18, height: 13)) { context, _ in
                context.rotate(by: .pi / 2)
                context.draw(image, in: R(0, -18, 13, 18))
            }
            try out.add("scrollKey.thumbAcross" + state, lying, ["whole": true])
        }
        out.place(
            "list", in: window, R(12, 20, w - 19, h - 58),
            ["anchor": "left right top bottom", "row": 13 / out.scale + 1, "scrollbar": 13, "arrows": false])
        for (action, x, anchor) in [
            ("playlistAdd", 14.0, "left bottom"), ("playlistRemove", 43, "left bottom"),
            ("playlistSelect", 72, "left bottom"), ("playlistMisc", 101, "left bottom"),
            ("playlistManage", w - 44, "right bottom"),
        ] { try button(action, window, action, R(x, h - 30, 22, 18), [], ["anchor": anchor]) }
        for (i, action) in ["previous", "play", "pause", "stop", "next", "open"].enumerated() {
            try button(
                "small" + action, window, action, R(w - 147 + CGFloat(i) * 10, h - 16, 10, 10), [],
                ["anchor": "right bottom"])
        }
        out.place(
            "text.total", in: window, R(w - 143, h - 28, 90, 6),
            pixel.merging(["text": "{selected}/{total}", "anchor": "right bottom"]) { $1 })
        out.place(
            "text.time", in: window, R(w - 84, h - 15, 30, 6),
            pixel.merging(["text": "{elapsed}", "anchor": "right bottom", "align": "right"]) { $1 })
        try button(
            "plClose", window, "close", R(w - 11, 3, 9, 9), [nil, cut(52, 42, 9, 9)], ["anchor": "right top"])
        out.place("resize", in: window, R(w - 20, h - 20, 20, 20), ["anchor": "right bottom"])
    }

    private func pixels(_ image: CGImage?) -> [UInt32] {
        guard let image else { return [] }
        var result = [UInt32](repeating: 0, count: image.width * image.height)
        let context = CGContext(
            data: &result, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: R(0, 0, CGFloat(image.width), CGFloat(image.height)))
        return result
    }
    // The alphabet for window titles has letters of different widths with a line between them.
    private func heading(_ title: String, _ y: CGFloat) -> CGImage? {
        guard let sheet = sheets["gen"], extent(sheet).height >= y + 7 else { return nil }
        let line = pixels(crop("gen", R(0, y, extent(sheet).width, 1))).prefix(sheet.width)
        let row = stride(from: 0, to: line.count, by: out.density).map { line[$0] }
        guard row.count > 1 else { return nil }
        var cells: [R] = []
        var start = 1
        for x in 1..<row.count where row[x] == row[0] {
            if x > start { cells.append(R(CGFloat(start), y, CGFloat(x - start), 7)) }
            start = x + 1
        }
        guard cells.count >= 26 else { return nil }
        let letters = title.uppercased().map { c -> R? in
            c.asciiValue.flatMap { (65...90).contains($0) ? cells[Int($0) - 65] : nil }
        }
        let last = pixels(crop("gen", R(cells[0].minX, y + 6, 1, 1)))
        let height: CGFloat = last.first == row[0] ? 6 : 7
        let width = letters.reduce(CGFloat.zero) { $0 + ($1?.width ?? 5) }
        return compose(NSSize(width: width, height: height)) { _, draw in
            var x: CGFloat = 0
            for cell in letters {
                if let cell, let image = crop("gen", R(cell.minX, y, cell.width, height)) {
                    draw(image, R(x, 0, cell.width, height))
                }
                x += cell?.width ?? 5
            }
        }
    }

    // The library and video windows share one frame in every classic skin that draws them.
    private func frames() throws {
        guard sheets["gen"] != nil else { return }
        for (i, name) in ["up", "down", "left", "right"].enumerated() {
            let x = CGFloat(i % 2) * 14
            let y: CGFloat = i < 2 ? 31 : 45
            try out.add("scrollKey." + name, sprite("genex", x, y, 14, 14))
            try out.add("scrollKey." + name + ":pressed", sprite("genex", x + 28, y, 14, 14))
        }
        try out.add("scrollKey.thumbAcross", sprite("genex", 84, 31, 28, 14), ["slice": [2, 4, 2, 4]])
        try out.add(
            "scrollKey.thumbAcross:pressed", sprite("genex", 84, 45, 28, 14), ["slice": [2, 4, 2, 4]])
        for (window, size, title) in [
            (SkinWindow.library, NSSize(width: 470, height: 230), "Media Library"),
            (.video, NSSize(width: 290, height: 220), "Video"),
        ] {
            let w = size.width
            let h = size.height
            out.open(window, size, ["resize": "both", "min": [275, 145]])
            func cut(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGImage? {
                sprite("gen", x, y, width, height)
            }
            let fill = compose(NSSize(width: 4, height: 4)) { context, _ in
                let color = crop("genex", R(52, 0, 1, 1)).map(SkinBuilder.average)
                let value = SkinFile.color(color ?? out.colors["case"] as? String ?? "") ?? 0
                context.setFillColor(NSColor(srgb: value).cgColor)
                context.fill(R(0, 0, 4, 4))
            }
            // Some skins leave the last row of this piece empty.
            let short = pixels(cut(127, 85, 1, 1)) == pixels(cut(126, 72, 1, 1))
            let bottom = compose(NSSize(width: 25, height: 14)) { _, draw in
                guard let piece = cut(127, 72, 25, short ? 13 : 14) else { return }
                draw(piece, R(0, 0, 25, 14))
                draw(piece, R(origin: .zero, size: extent(piece)))
            }
            var pieces: [(String, CGImage?, R, String, Bool)] = [
                ("Fill", fill, R(8, 18, w - 14, h - 28), "left right top bottom", false)
            ]
            let names = [heading(title, 88), heading(title, 96)]
            let half: CGFloat = (names[0].map { extent($0).width } ?? 100) > 60 ? 50 : 25
            for (suffix, y, when) in [("", 0.0, "active"), ("Off", 21, "!active")] {
                pieces += [
                    (
                        "Top" + suffix, cut(104, y, 25, 20), R(25, 0, w - 50, 20), "left right top|" + when,
                        true
                    ),
                    (
                        "Name" + suffix, cut(52, y, 25, 20), R(w / 2 - half, 0, half * 2, 20),
                        "center top|" + when, true
                    ),
                    (
                        "NameLeft" + suffix, cut(26, y, 25, 20), R(w / 2 - half - 25, 0, 25, 20),
                        "center top|" + when, false
                    ),
                    (
                        "NameRight" + suffix, cut(78, y, 25, 20), R(w / 2 + half, 0, 25, 20),
                        "center top|" + when, false
                    ),
                    ("TopLeft" + suffix, cut(0, y, 25, 20), R(0, 0, 25, 20), "left top|" + when, false),
                    (
                        "TopRight" + suffix, cut(130, y, 25, 20), R(w - 25, 0, 25, 20), "right top|" + when,
                        false
                    ),
                ]
            }
            pieces += [
                ("Left", cut(127, 42, 11, 29), R(0, 20, 11, h - 34), "left top bottom", true),
                ("Right", cut(139, 42, 8, 29), R(w - 8, 20, 8, h - 34), "right top bottom", true),
                ("Bottom", bottom, R(125, h - 14, w - 250, 14), "left right bottom", true),
                ("BottomLeft", cut(0, 42, 125, 14), R(0, h - 14, 125, 14), "left bottom", false),
                ("BottomRight", cut(0, 57, 125, 14), R(w - 125, h - 14, 125, 14), "right bottom", false),
            ]
            try edges(window, size, pieces)
            for (image, when) in zip(names, ["active", "!active"]) {
                guard let image else { continue }
                let width = extent(image).width
                try picture(
                    window.rawValue + "Heading" + (when == "active" ? "" : "Off"), window, image,
                    R(((w - width) / 2).rounded(), 4, width, extent(image).height),
                    ["anchor": "center top", "when": when])
            }
            if names[0] == nil {
                out.place(
                    "text.name", in: window, R(w / 2 - half, 4, half * 2, 10),
                    ["text": title, "align": "center", "size": 7, "anchor": "center top"])
            }
            try button(
                window.rawValue + "Close", window, "close", R(w - 11, 3, 9, 9), [nil, cut(148, 42, 9, 9)],
                ["anchor": "right top"])
            let row = h - 28
            var x: CGFloat = 13
            func caps(_ list: [(String, CGFloat)]) {
                for (name, width) in list {
                    out.place(name, in: window, R(x, row, width, 12), ["anchor": "left bottom"])
                    x += width + 2
                }
            }
            if window == .library {
                out.place("search", in: window, R(108, 21, w - 118, 12), ["anchor": "left right top"])
                out.place("sidebar", in: window, R(13, 21, 92, row - 23), ["anchor": "left top bottom"])
                out.place(
                    "list", in: window, R(108, 35, w - 118, row - 37), ["anchor": "left right top bottom"])
                caps([
                    ("cap.libraryMenu", 44), ("cap.play", 34), ("cap.enqueue", 48), ("cap.bookmark", 54),
                    ("cap.remove", 46), ("cap.filter", 44),
                ])
            } else {
                out.place(
                    "screen", in: window, R(11, 20, w - 19, row - 22), ["anchor": "left right top bottom"])
                caps([
                    ("cap.play", 40), ("cap.normalVideo", 24), ("cap.doubleVideo", 24), ("cap.external", 92),
                ])
            }
        }
    }
}
