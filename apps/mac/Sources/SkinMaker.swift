import AppKit
import ImageIO
import Vision

// Winamp --skin-from-image <picture> "<name>" <new folder> makes a finished skin that an agent can then change.
enum SkinMaker {
    static let flag = "--skin-from-image"
    static let isRequested = CommandLine.arguments.contains(flag)

    static func run() -> Int32 {
        let arguments = CommandLine.arguments
        guard let start = arguments.firstIndex(of: flag), arguments.count == start + 4 else {
            print("Usage: Winamp \(flag) <picture> \"<skin name>\" <new folder>")
            return 2
        }
        do {
            let folder = URL(fileURLWithPath: arguments[start + 3], isDirectory: true)
            let palette = try make(
                URL(fileURLWithPath: arguments[start + 1]), name: arguments[start + 2].oneLine, in: folder)
            print("Colors in the picture: " + palette.found.map(\.hex).joined(separator: " "))
            print("Made " + folder.path)
            return 0
        } catch {
            print("Error: " + error.localizedDescription)
            return 1
        }
    }

    static func make(_ file: URL, name: String, in folder: URL) throws -> SkinPalette {
        guard !FileManager.default.fileExists(atPath: folder.appendingPathComponent(SkinFile.fileName).path) else {
            throw SkinError("There is already a skin in " + folder.path)
        }
        let photo = try read(file)
        let palette = SkinPalette(photo)
        let center = subject(photo)
        let art = folder.appendingPathComponent("art", isDirectory: true)
        let wide = NSSize(width: 1700, height: 778)
        let tall = NSSize(width: 1800, height: 1200)
        let player = try draw(wide) { context, area in
            place(photo, in: area, around: center, context)
            shade(area, from: palette.scrim, at: [(0, 0.62), (0.2, 0.1), (0.45, 0)], context)
        }
        let window = try draw(tall) { context, area in place(photo, in: area, around: center, context) }
        let soft = try draw(NSSize(width: 900, height: 600)) { context, area in
            let blurred = CIImage(cgImage: window).clampedToExtent().applyingGaussianBlur(sigma: 36)
            if let image = CIContext().createCGImage(blurred, from: R(0, 0, tall.width, tall.height)) {
                context.draw(image, in: area)
            }
            context.setFillColor(palette.scrim.withAlphaComponent(palette.veil(window)).cgColor)
            context.fill(area)
        }
        let json = try palette.json(name: name, display: palette.veil(player), list: max(0.8, palette.veil(window)))
        _ = try SkinFile(json)
        try FileManager.default.createDirectory(at: art, withIntermediateDirectories: true)
        for (name, image) in [("player", player), ("window", window), ("soft", soft)] {
            guard let data = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.9])
            else { throw SkinError("Couldn’t save the pictures") }
            try data.write(to: art.appendingPathComponent(name + ".jpg"))
        }
        for (name, drawing) in palette.drawings(display: palette.veil(player), list: max(0.8, palette.veil(window))) {
            try Data(drawing.utf8).write(to: art.appendingPathComponent(name + ".svg"))
        }
        try json.write(to: folder.appendingPathComponent(SkinFile.fileName))
        return palette
    }

    // Turns the picture upright, puts a see-through one on a backdrop and gives a logo room to breathe.
    private static func read(_ file: URL) throws -> CGImage {
        guard let data = try? Data(contentsOf: file) else { throw SkinError("Can’t read " + file.path) }
        var picture: CGImage?
        if file.pathExtension.lowercased() == "svg", let drawing = NSImage(data: data), drawing.isValid,
            drawing.size.width >= 1, drawing.size.height >= 1
        {
            let scale = 2400 / max(drawing.size.width, drawing.size.height)
            var area = R(0, 0, drawing.size.width * scale, drawing.size.height * scale)
            picture = drawing.cgImage(forProposedRect: &area, context: nil, hints: nil)
        } else if let source = CGImageSourceCreateWithData(data as CFData, nil) {
            picture = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 3200,
                ] as CFDictionary)
        }
        guard let picture else { throw SkinError(file.lastPathComponent + " is not a picture this Mac can read") }
        let grid = Grid(picture, 96)
        guard let backdrop = grid.backdrop, let box = grid.box(against: backdrop) else { return picture }
        let crop = R(
            box.minX * CGFloat(picture.width), box.minY * CGFloat(picture.height), box.width * CGFloat(picture.width),
            box.height * CGFloat(picture.height)
        ).integral
        guard let subject = picture.cropping(to: crop) else { return picture }
        let height = max(crop.height * 1.5, crop.width * 1.35 / 1.9)
        return try draw(NSSize(width: (height * 1.9).rounded(), height: height.rounded())) { context, area in
            context.setFillColor(CGColor(srgbRed: backdrop.x, green: backdrop.y, blue: backdrop.z, alpha: 1))
            context.fill(area)
            context.draw(
                subject,
                in: R(area.midX - crop.width / 2, area.midY - crop.height / 2, crop.width, crop.height))
        }
    }

    // The middle of what people look at first, from the top left, 0 to 1.
    private static func subject(_ image: CGImage) -> P {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let areas = request.results?.first?.salientObjects, let first = areas.first else { return P(x: 0.5, y: 0.5) }
        let box = areas.dropFirst().reduce(first.boundingBox) { $0.union($1.boundingBox) }
        return P(x: box.midX, y: 1 - box.midY)
    }

    private static func draw(_ size: NSSize, _ body: (CGContext, R) -> Void) throws -> CGImage {
        guard
            let context = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw SkinError("Couldn’t draw the pictures") }
        context.interpolationQuality = .high
        body(context, R(origin: .zero, size: size))
        guard let image = context.makeImage() else { throw SkinError("Couldn’t draw the pictures") }
        return image
    }
    private static func place(_ image: CGImage, in area: R, around center: P, _ context: CGContext) {
        let scale = max(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
        let (width, height) = (CGFloat(image.width) * scale, CGFloat(image.height) * scale)
        let x = min(0, max(area.width - width, area.width / 2 - center.x * width))
        let y = min(0, max(area.height - height, area.height / 2 - (1 - center.y) * height))
        context.draw(image, in: R(x, y, width, height))
    }
    // Stops run from the bottom of the area to the top.
    private static func shade(_ area: R, from color: NSColor, at stops: [(CGFloat, CGFloat)], _ context: CGContext) {
        let colors = stops.map { color.withAlphaComponent($0.1).cgColor }
        guard let ramp = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: stops.map(\.0)) else { return }
        context.drawLinearGradient(ramp, start: .zero, end: P(x: 0, y: area.height), options: [])
    }

    // A small copy of a picture to measure.
    struct Grid {
        let side: Int
        private(set) var pixels: [SIMD4<Double>] = []

        init(_ image: CGImage, _ side: Int) {
            self.side = side
            var bytes = [UInt8](repeating: 0, count: side * side * 4)
            bytes.withUnsafeMutableBytes { buffer in
                let context = CGContext(
                    data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                context?.interpolationQuality = .high
                context?.draw(image, in: R(0, 0, CGFloat(side), CGFloat(side)))
            }
            pixels = (0..<side * side).map { i in
                let alpha = Double(bytes[i * 4 + 3]) / 255
                guard alpha > 0.01 else { return .zero }
                return SIMD4(
                    min(1, Double(bytes[i * 4]) / 255 / alpha), min(1, Double(bytes[i * 4 + 1]) / 255 / alpha),
                    min(1, Double(bytes[i * 4 + 2]) / 255 / alpha), alpha)
            }
        }
        // The plain color around a logo, or nothing when the picture reaches its edges.
        var backdrop: SIMD3<Double>? {
            let edge = pixels.indices.filter {
                let (x, y) = ($0 % side, $0 / side)
                return min(x, y) < 2 || max(x, y) >= side - 2
            }.map { pixels[$0] }
            if edge.filter({ $0.w < 0.1 }).count * 10 > edge.count * 9 {
                let solid = pixels.filter { $0.w > 0.5 }
                let light = solid.reduce(0) { $0 + SkinShade(SIMD3($1.x, $1.y, $1.z)).light } / Double(max(1, solid.count))
                return SkinShade(light: light > 0.5 ? 0.2 : 0.93, a: 0, b: 0).rgb
            }
            let middle = edge.reduce(SIMD4<Double>.zero, +) / Double(edge.count)
            let near = edge.filter { ($0 - middle).max() < 0.05 && ($0 - middle).min() > -0.05 }
            return near.count * 20 > edge.count * 19 ? SIMD3(middle.x, middle.y, middle.z) : nil
        }
        func box(against backdrop: SIMD3<Double>) -> R? {
            let found = pixels.indices.filter {
                let gap = SIMD3(pixels[$0].x, pixels[$0].y, pixels[$0].z) - backdrop
                return pixels[$0].w > 0.1 && max(gap.max(), -gap.min()) > 0.1
            }
            guard found.count > 8 else { return nil }
            let (xs, ys) = (found.map { $0 % side }, found.map { $0 / side })
            let step = 1 / CGFloat(side)
            return R(
                CGFloat(xs.min()!) * step, CGFloat(ys.min()!) * step, CGFloat(xs.max()! - xs.min()! + 1) * step,
                CGFloat(ys.max()! - ys.min()! + 1) * step)
        }
    }
}

// A color in Oklab, where equal steps look equal.
struct SkinShade {
    var light: Double
    var a: Double
    var b: Double
    var chroma: Double { hypot(a, b) }

    init(light: Double, a: Double, b: Double) {
        self.light = light
        self.a = a
        self.b = b
    }
    init(_ rgb: SIMD3<Double>) {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let (r, g, b) = (linear(rgb.x), linear(rgb.y), linear(rgb.z))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        light = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
        a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
        self.b = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
    }
    private var linear: SIMD3<Double> {
        let l = pow(light + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(light - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(light - 0.0894841775 * a - 1.291485548 * b, 3)
        return SIMD3(
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s)
    }
    var rgb: SIMD3<Double> {
        // Lower the strength of a color that no screen can show until it fits.
        var shade = self
        for _ in 0..<40 where shade.linear.min() < -0.001 || shade.linear.max() > 1.001 {
            shade.a *= 0.94
            shade.b *= 0.94
        }
        let c = shade.linear.clamped(lowerBound: .zero, upperBound: .one)
        func curve(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        return SIMD3(curve(c.x), curve(c.y), curve(c.z))
    }
    var hex: String { color.hex }
    var color: NSColor { NSColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1) }
    func at(_ light: Double, chroma limit: ClosedRange<Double>) -> SkinShade {
        let size = min(limit.upperBound, max(chroma < 0.02 ? chroma : limit.lowerBound, chroma))
        let scale = chroma > 0.0001 ? size / chroma : 0
        return SkinShade(light: light, a: a * scale, b: b * scale)
    }
    // Moves toward black or white until the words can be read.
    func readable(on surface: NSColor, _ minimum: CGFloat) -> SkinShade {
        var shade = self
        let step = surface.luminance > 0.179 ? -0.02 : 0.02
        while shade.color.contrast(surface) < minimum, (0.0...1).contains(shade.light + step) { shade.light += step }
        return shade
    }
}

extension NSColor {
    func contrast(_ other: NSColor) -> CGFloat {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

struct SkinPalette {
    let found: [SkinShade]
    let isLight: Bool
    private let base, accent, second: SkinShade
    // What a surface over the picture is tinted with to keep its words readable.
    var scrim: NSColor { (isLight ? base.at(0.97, chroma: 0...0.02) : base.at(0.13, chroma: 0...0.04)).color }
    private var glass: SkinShade { base.at(0.16, chroma: 0.01...0.05) }
    private var paper: SkinShade { isLight ? base.at(0.96, chroma: 0...0.02) : base.at(0.17, chroma: 0...0.05) }

    init(_ image: CGImage) {
        let grid = SkinMaker.Grid(image, 72).pixels.map { SkinShade(SIMD3($0.x, $0.y, $0.z)) }
        var middles = [SkinShade]()
        // Start from colors far apart, so that a small bright detail gets its own group.
        middles.append(grid[grid.count / 2])
        func gap(_ a: SkinShade, _ b: SkinShade) -> Double {
            let light = (a.light - b.light) * 0.6
            return light * light + 4 * ((a.a - b.a) * (a.a - b.a) + (a.b - b.b) * (a.b - b.b))
        }
        while middles.count < 7 {
            middles.append(grid.max { x, y in middles.map { gap(x, $0) }.min()! < middles.map { gap(y, $0) }.min()! }!)
        }
        var counts = [Int](repeating: 0, count: middles.count)
        for _ in 0..<12 {
            var sums = [SIMD3<Double>](repeating: .zero, count: middles.count)
            counts = [Int](repeating: 0, count: middles.count)
            for shade in grid {
                let i = middles.indices.min { gap(shade, middles[$0]) < gap(shade, middles[$1]) }!
                sums[i] += SIMD3(shade.light, shade.a, shade.b)
                counts[i] += 1
            }
            for i in middles.indices where counts[i] > 0 {
                let c = sums[i] / Double(counts[i])
                middles[i] = SkinShade(light: c.x, a: c.y, b: c.z)
            }
        }
        let groups = middles.indices.filter { counts[$0] * 500 > grid.count }.sorted { counts[$0] > counts[$1] }
        found = groups.map { middles[$0] }
        let mean = grid.reduce(0) { $0 + $1.light } / Double(grid.count)
        isLight = mean > 0.72
        func share(_ i: Int) -> Double { Double(counts[i]) / Double(grid.count) }
        // Gray areas say little about a picture, so a large color wins over a larger gray.
        let body = groups.max { share($0) * (0.04 + middles[$0].chroma) < share($1) * (0.04 + middles[$1].chroma) }!
        base = middles[body]
        func appeal(_ i: Int, away from: [SkinShade]) -> Double {
            let far = from.map { hypot(middles[i].a - $0.a, middles[i].b - $0.b) }.min() ?? 0
            return (middles[i].chroma + 1.5 * far * min(1, middles[i].chroma / 0.06)) * pow(share(i), 0.22) * (middles[i].light < 0.25 ? 0.4 : 1)
        }
        let base = base
        let first = groups.max { appeal($0, away: [base]) < appeal($1, away: [base]) }!
        accent = middles[first]
        let accent = accent
        second = middles[groups.max { appeal($0, away: [base, accent]) < appeal($1, away: [base, accent]) }!]
    }

    // How strongly to cover a picture so that nearly all of it stays calm behind small words.
    func veil(_ image: CGImage) -> CGFloat {
        let levels = SkinMaker.Grid(image, 48).pixels.map {
            NSColor(srgbRed: $0.x, green: $0.y, blue: $0.z, alpha: 1)
        }.sorted { $0.luminance < $1.luminance }
        let worst = levels[isLight ? levels.count / 20 : levels.count * 19 / 20]
        let ink: NSColor = isLight ? .black : .white
        for step in stride(from: CGFloat(0.5), to: 0.92, by: 0.04) {
            if ink.contrast(worst.blended(withFraction: step, of: scrim) ?? scrim) >= 9 { return step }
        }
        return 0.92
    }

    func drawings(display: CGFloat, list: CGFloat) -> [(String, String)] {
        let edge = isLight ? "#000000" : "#FFFFFF"
        let tint = scrim.hex
        func number(_ value: CGFloat) -> String { String(format: "%.2f", value) }
        func band(_ height: Int, _ top: CGFloat, _ bottom: CGFloat) -> String {
            """
            <svg xmlns="http://www.w3.org/2000/svg" width="40" height="\(height)" viewBox="0 0 40 \(height)">
              <defs><linearGradient id="a" x2="0" y2="1"><stop stop-color="\(tint)" stop-opacity="\(number(top))"/><stop offset="1" stop-color="\(tint)" stop-opacity="\(number(bottom))"/></linearGradient></defs>
              <rect width="40" height="\(height)" fill="url(#a)"/>
            </svg>

            """
        }
        let strong = max(0.6, display)
        return [
            ("titlebar", band(22, strong, strong - 0.06)), ("menubar", band(21, strong - 0.06, strong - 0.25)),
            (
                "display",
                """
                <svg xmlns="http://www.w3.org/2000/svg" width="80" height="77" viewBox="0 0 80 77">
                  <defs><linearGradient id="g" x2="0" y2="1"><stop stop-color="#FFFFFF" stop-opacity="0.22"/><stop offset="0.45" stop-color="#FFFFFF" stop-opacity="0.04"/><stop offset="0.46" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient></defs>
                  <rect x="0.5" y="0.5" width="79" height="76" rx="9" fill="\(glass.hex)" fill-opacity="\(number(max(0.72, display)))"/>
                  <rect x="1.5" y="1.5" width="77" height="74" rx="8" fill="url(#g)"/>
                  <rect x="0.75" y="0.75" width="78.5" height="75.5" rx="8.75" fill="none" stroke="#000000" stroke-opacity="0.65" stroke-width="1.5"/>
                  <rect x="2" y="2" width="76" height="73" rx="7.5" fill="none" stroke="#FFFFFF" stroke-opacity="0.22"/>
                </svg>

                """
            ),
            (
                "list",
                """
                <svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 40 40">
                  <rect width="40" height="40" fill="\(paper.hex)" fill-opacity="\(number(list))"/>
                  <rect x="0.5" y="0.5" width="39" height="39" fill="none" stroke="\(edge)" stroke-opacity="0.16"/>
                </svg>

                """
            ),
        ]
    }

    func json(name: String, display: CGFloat, list: CGFloat) throws -> Data {
        let body = base.at(isLight ? 0.8 : 0.36, chroma: 0...0.11)
        var key = accent.at(min(0.8, max(0.62, accent.light)), chroma: 0.08...0.2)
        // Buttons that would melt into the case turn light or dark instead.
        if abs(key.light - body.light) < 0.14, hypot(key.a - body.a, key.b - body.b) < 0.07 {
            key = accent.at(isLight ? 0.45 : 0.86, chroma: 0...0.1)
        }
        let glow = accent.at(0.83, chroma: 0.1...0.17)
        let words = accent.at(0.92, chroma: 0.02...0.07).readable(on: glass.color, 9)
        let ink = SkinShade(light: isLight ? 0.2 : 0.98, a: base.a * 0.1, b: base.b * 0.1)
        let row = ink.readable(on: paper.color, 9)
        let chosen = accent.at(isLight ? 0.52 : 0.5, chroma: 0.04...0.15)
        let panel = base.at(isLight ? 0.94 : 0.24, chroma: 0...0.06)
        func three(_ shade: SkinShade) -> [String] {
            [
                SkinShade(light: shade.light * 0.5, a: shade.a * 0.8, b: shade.b * 0.8).hex, shade.hex,
                SkinShade(light: min(0.98, shade.light + 0.2), a: shade.a * 0.6, b: shade.b * 0.6).hex,
            ]
        }
        let quiet = isLight ? 0.36 : 0.84
        let colors: [(String, Any)] = [
            ("case", three(body)), ("shelf", body.hex), ("titlebar", panel.hex),
            ("titlebarText", [SkinShade(light: quiet - 0.04, a: 0, b: 0).hex, SkinShade(light: quiet, a: 0, b: 0).hex, ink.hex]),
            ("trim", three(body)), ("menu", panel.hex), ("menuText", ink.readable(on: panel.color, 7).hex),
            ("buttons", three(key)), ("buttonText", key.at(0.16, chroma: 0...0.04).readable(on: key.color, 5).hex),
            ("scrollbar", three(key)), ("caseText", ink.readable(on: body.color, 5).hex),
            ("equalizerText", ink.readable(on: body.color.blended(withFraction: 0.35, of: .black) ?? body.color, 5).hex),
            ("shelfText", ink.readable(on: scrim, 7).hex), ("display", glass.hex), ("displayText", words.hex),
            ("ticker", glass.hex), ("tickerText", words.hex), ("windowshadeText", words.hex),
            ("spectrum", [second.at(0.72, chroma: 0.1...0.2).hex, glow.hex, words.hex]),
            ("list", paper.hex), ("listText", row.hex),
            ("listPlayingText", accent.at(isLight ? 0.45 : 0.85, chroma: 0.06...0.17).readable(on: paper.color, 5).hex),
            ("selection", chosen.hex),
            ("selectionText", SkinShade(light: 0.99, a: 0, b: 0).readable(on: chosen.color, 4.5).hex),
            ("progress", glow.hex), ("lamp", glow.hex), ("activeIcon", key.at(0.99, chroma: 0...0.02).hex),
            ("logo", glow.hex),
        ]
        func edges(_ file: String, _ edge: Int) -> [String: Any] {
            ["image": "art/" + file, "slice": [edge, edge, edge, edge]]
        }
        let photo: [String: Any] = ["image": "art/window.jpg", "fill": true]
        let calm: [String: Any] = ["image": "art/soft.jpg", "fill": true]
        let art: [(String, Any)] = [
            ("player", ["image": "art/player.jpg", "fill": true] as [String: Any]), ("window", photo),
            ("window.dialog", calm), ("window.notification", edges("display.svg", 12)), ("windowshade", calm),
            ("titlebar", "art/titlebar.svg"), ("menubar", "art/menubar.svg"), ("display", edges("display.svg", 12)),
            ("list", edges("list.svg", 2)), ("trim", "none"), ("tray", "none"), ("capSocket", "none"), ("grip", "none"),
            ("casing", "none"), ("flap", "none"), ("hood", "none"),
        ]
        // Written by hand to keep the order, with one setting on each line.
        func text(_ value: Any) throws -> String {
            String(
                decoding: try JSONSerialization.data(
                    withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes, .sortedKeys]), as: UTF8.self)
        }
        func block(_ entries: [(String, Any)]) throws -> String {
            try entries.map { "    \"\($0.0)\": " + (try text($0.1)) }.joined(separator: ",\n")
        }
        return Data(
            """
            {
              "format": 1,
              "name": \(try text(name)),
              "corners": 9,
              "colors": {
            \(try block(colors))
              },
              "art": {
            \(try block(art))
              }
            }

            """.utf8)
    }
}
