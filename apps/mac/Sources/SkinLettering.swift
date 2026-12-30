import AppKit
import Vision
import simd

// Reads the small smoothed labels of an old skin. Each word it could be is drawn, shrunk to the size of the
// skin and compared with the real pixels. The best one can then be drawn again at any size.
struct SkinLettering {
    typealias Color = SIMD3<Float>

    // One label, in the same place on every picture of its control.
    struct Label {
        var words: [String]
        var files: [String]
        var area: R
        // Labels in one row are written alike, so each takes the word at the same index.
        var row: String?
        var isTitle = false
        var isIcon = false
    }

    // A word drawn large, as running sums, so that the share of any rectangle it covers is four lookups.
    final class Shape {
        let word: String
        let width: Int
        let height: Int
        private var sums: [Float] = []

        private static func icon(_ word: String) -> CGPath? {
            let path = CGMutablePath()
            func triangle(_ points: [(CGFloat, CGFloat)]) {
                path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                path.closeSubpath()
            }
            switch word {
            case "⏮":
                path.addRect(R(0, 0, 16, 60))
                triangle([(60, 0), (60, 60), (18, 30)])
            case "⏭":
                path.addRect(R(44, 0, 16, 60))
                triangle([(0, 0), (0, 60), (42, 30)])
            case "⏸":
                path.addRect(R(0, 0, 22, 60))
                path.addRect(R(38, 0, 22, 60))
            case "⏹": path.addRect(R(0, 0, 60, 60))
            case "▶": triangle([(0, 0), (0, 60), (60, 30)])
            case "▲": triangle([(0, 0), (60, 0), (30, 60)])
            case "⏏":
                path.addRect(R(0, 0, 60, 14))
                triangle([(0, 22), (60, 22), (30, 60)])
            default: return nil
            }
            return path
        }
        private static func letters(_ word: String, _ font: NSFont, _ tracking: CGFloat) -> CGPath {
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(
                    string: word, attributes: [.font: font, .kern: tracking * font.pointSize]))
            let outline = CGMutablePath()
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let count = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: count)
                var points = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                CTRunGetPositions(run, CFRange(), &points)
                let attributes = CTRunGetAttributes(run) as NSDictionary
                let used = attributes[kCTFontAttributeName] as! CTFont
                for (glyph, point) in zip(glyphs, points) {
                    if let path = CTFontCreatePathForGlyph(used, glyph, nil) {
                        outline.addPath(path, transform: .init(translationX: point.x, y: point.y))
                    }
                }
            }
            return outline
        }

        init?(_ word: String, _ font: NSFont, tracking: CGFloat) {
            let outline = Self.icon(word) ?? Self.letters(word, font, tracking)
            let box = outline.boundingBoxOfPath
            guard !outline.isEmpty, box.width > 1, box.height > 1 else { return nil }
            self.word = word
            width = Int(box.width.rounded(.up))
            height = Int(box.height.rounded(.up))
            let (width, height) = (width, height)
            var bytes = [UInt8](repeating: 0, count: width * height)
            bytes.withUnsafeMutableBytes {
                guard
                    let context = CGContext(
                        data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: CGImageAlphaInfo.none.rawValue)
                else { return }
                context.setFillColor(gray: 1, alpha: 1)
                context.translateBy(x: -box.minX, y: -box.minY)
                context.addPath(outline)
                context.fillPath()
            }
            sums = [Float](repeating: 0, count: (width + 1) * (height + 1))
            for y in 0..<height {
                var row: Float = 0
                for x in 0..<width {
                    row += Float(bytes[y * width + x]) / 255
                    sums[(y + 1) * (width + 1) + x + 1] = sums[y * (width + 1) + x + 1] + row
                }
            }
        }
        private func sum(_ x: Float, _ y: Float) -> Float {
            let (x, y) = (min(Float(width), max(0, x)), min(Float(height), max(0, y)))
            let (x0, y0) = (min(width - 1, Int(x)), min(height - 1, Int(y)))
            let (tx, ty) = (x - Float(x0), y - Float(y0))
            let i = y0 * (width + 1) + x0
            let top = sums[i] + (sums[i + 1] - sums[i]) * tx
            let low = sums[i + width + 1] + (sums[i + width + 2] - sums[i + width + 1]) * tx
            return top + (low - top) * ty
        }
        // How much of each pixel the word covers when it fills the box.
        func cover(_ box: Box, _ w: Int, _ h: Int, factor: Int = 1) -> [Float] {
            let across = Float(width) / (box.x1 - box.x0)
            let down = Float(height) / (box.y1 - box.y0)
            let step = 1 / Float(factor)
            let area = across * down * step * step
            let (columns, rows) = (w * factor, h * factor)
            var corners = [Float](repeating: 0, count: (columns + 1) * (rows + 1))
            for y in 0...rows {
                for x in 0...columns {
                    corners[y * (columns + 1) + x] = sum(
                        (Float(x) * step - box.x0) * across, (Float(y) * step - box.y0) * down)
                }
            }
            var result = [Float](repeating: 0, count: columns * rows)
            for y in 0..<rows {
                for x in 0..<columns {
                    let i = y * (columns + 1) + x
                    let inside =
                        corners[i + columns + 2] - corners[i + columns + 1] - corners[i + 1] + corners[i]
                    result[y * columns + x] = min(1, max(0, inside / area))
                }
            }
            return result
        }
    }
    struct Box {
        var x0: Float
        var y0: Float
        var x1: Float
        var y1: Float
    }
    struct Patch {
        let w: Int
        let h: Int
        var colors: [Color]
    }
    struct Fit {
        var shape: Shape
        var box: Box
        var style: Int
        // What the word leaves unexplained, as a share of what no word at all would.
        var miss: Float
        var plates: [Patch]
        var inks: [Color]
    }

    static let styles: [(font: NSFont, tracking: CGFloat)] = {
        let size: CGFloat = 60
        var fonts: [NSFont] = []
        for width in [NSFont.Width.standard, .expanded] {
            for weight in [NSFont.Weight.semibold, .heavy] {
                fonts.append(.systemFont(ofSize: size, weight: weight, width: width))
            }
        }
        fonts += ["Arial-Black", "Verdana-Bold", "Verdana", "Copperplate-Bold"].compactMap { NSFont(name: $0, size: size) }
        return fonts.flatMap { font in [0.02, 0.12].map { (font, $0) } }
    }()

    // Split what is seen into a smooth plate and one flat ink on top of it.
    private static let stiff: Float = 0.12
    static func split(_ seen: Patch, _ cover: [Float], rounds: Int, plate start: [Color]? = nil)
        -> (cost: Float, plate: [Color], ink: Color)
    {
        let (w, h) = (seen.w, seen.h)
        var plate = start ?? seen.colors
        var ink = Color.zero
        var weight: Float = 0
        for a in cover { weight += a * a }
        for _ in 0..<rounds {
            if weight > 0.01 {
                var sum = Color.zero
                for i in cover.indices where cover[i] > 0 {
                    sum += (seen.colors[i] - plate[i] * (1 - cover[i])) * cover[i]
                }
                ink = (sum / weight).clamped(lowerBound: .zero, upperBound: .one)
            }
            for y in 0..<h {
                for x in 0..<w {
                    let i = y * w + x
                    var near = Color.zero
                    var count: Float = 0
                    if x > 0 { near += plate[i - 1]; count += 1 }
                    if x < w - 1 { near += plate[i + 1]; count += 1 }
                    if y > 0 { near += plate[i - w]; count += 1 }
                    if y < h - 1 { near += plate[i + w]; count += 1 }
                    let open = 1 - cover[i]
                    let own = (seen.colors[i] - ink * cover[i]) * open
                    plate[i] = (own + near * stiff) / (open * open + count * stiff)
                }
            }
        }
        var cost: Float = 0
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                let d = seen.colors[i] - plate[i] * (1 - cover[i]) - ink * cover[i]
                cost += simd_dot(d, d)
                if x < w - 1 { let g = plate[i] - plate[i + 1]; cost += stiff * simd_dot(g, g) }
                if y < h - 1 { let g = plate[i] - plate[i + w]; cost += stiff * simd_dot(g, g) }
            }
        }
        return (cost, plate, ink)
    }

    // Lettering changes from pixel to pixel along its rows. A plate does not.
    static func findBox(_ patches: [Patch]) -> Box? {
        guard let first = patches.first, first.w > 5, first.h > 4 else { return nil }
        let (w, h) = (first.w, first.h)
        var change = [Float](repeating: 0, count: w * h)
        for patch in patches {
            for y in 0..<h {
                for x in 1..<w - 1 {
                    let i = y * w + x
                    let d = patch.colors[i - 1] + patch.colors[i + 1] - patch.colors[i] * 2
                    change[i] += simd_length(d)
                }
            }
        }
        let rows = (0..<h).map { y in (0..<w).reduce(Float(0)) { $0 + change[y * w + $1] } }
        guard let top = rows.indices.max(by: { rows[$0] < rows[$1] }), rows[top] > 0.05 else { return nil }
        var (y0, y1) = (top, top)
        while y0 > 0, rows[y0 - 1] > rows[top] * 0.4 { y0 -= 1 }
        while y1 < h - 1, rows[y1 + 1] > rows[top] * 0.4 { y1 += 1 }
        let columns = (0..<w).map { x in (y0...y1).reduce(Float(0)) { $0 + change[$1 * w + x] } }
        let limit = columns.max()! * 0.3
        guard let x0 = columns.firstIndex(where: { $0 > limit }),
            let x1 = columns.lastIndex(where: { $0 > limit }), x1 - x0 > 2
        else { return nil }
        return Box(x0: Float(x0), y0: Float(y0), x1: Float(x1 + 1), y1: Float(y1 + 1))
    }

    static func fit(_ patches: [Patch], words: [String], styles chosen: [Int]? = nil, near given: Box? = nil,
        slack: Float = 1.5)
        -> [Fit]
    {
        guard let start = given ?? findBox(patches), let first = patches.first else { return [] }
        let (w, h) = (first.w, first.h)
        let empty = [Float](repeating: 0, count: w * h)
        let bare = patches.map { split($0, empty, rounds: 30) }
        let whole = bare.reduce(Float(0)) { $0 + $1.cost }
        var tasks = [(word: String, style: Int)]()
        for word in words { for style in chosen ?? Array(styles.indices) { tasks.append((word, style)) } }
        var fits = [Fit?](repeating: nil, count: tasks.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: tasks.count) { n in
            let (word, style) = tasks[n]
            guard let shape = Shape(word, styles[style].font, tracking: styles[style].tracking) else { return }
            func cost(_ box: Box, rounds: Int) -> Float {
                let cover = shape.cover(box, w, h)
                return patches.indices.reduce(Float(0)) { sum, i in
                    sum + split(patches[i], cover, rounds: rounds, plate: bare[i].plate).cost
                }
            }
            func isAllowed(_ box: Box) -> Bool {
                box.x0 >= 0 && box.y0 >= 0 && box.x1 <= Float(w) && box.y1 <= Float(h) && box.y1 - box.y0 >= 2
                    && box.x1 - box.x0 >= Float(word.count) * 1.8
            }
            var box = start
            var best = Float.infinity
            let slack = slack == 0 ? [0] : [-slack, 0, slack]
            for left in slack {
                for right in slack {
                    for low in given == nil ? [Float(0), 1] : [0] {
                        var next = start
                        next.x0 = max(0, start.x0 + left)
                        next.x1 = min(Float(w), start.x1 + right)
                        next.y1 = min(Float(h), start.y1 + low)
                        guard isAllowed(next) else { continue }
                        let value = cost(next, rounds: 6)
                        if value < best { (best, box) = (value, next) }
                    }
                }
            }
            guard best < .infinity else { return }
            best = cost(box, rounds: 8)
            for step in [Float(1), 0.5, 0.25, 0.125] {
                for _ in 0..<4 {
                    var moved = false
                    for (a, b, c, d) in [
                        (1, 0, 1, 0), (0, 1, 0, 1), (1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1),
                    ] as [(Float, Float, Float, Float)] {
                        for way in [-step, step] {
                            let next = Box(
                                x0: box.x0 + a * way, y0: box.y0 + b * way, x1: box.x1 + c * way,
                                y1: box.y1 + d * way)
                            guard isAllowed(next) else { continue }
                            let value = cost(next, rounds: 8)
                            if value < best - 1e-6 { (best, box, moved) = (value, next, true) }
                        }
                    }
                    if !moved { break }
                }
            }
            let cover = shape.cover(box, w, h)
            let parts = patches.indices.map { split(patches[$0], cover, rounds: 40, plate: bare[$0].plate) }
            let miss = parts.reduce(Float(0)) { $0 + $1.cost } / max(1e-6, whole)
            let made = Fit(
                shape: shape, box: box, style: style, miss: miss,
                plates: parts.map { Patch(w: w, h: h, colors: $0.plate) }, inks: parts.map(\.ink))
            lock.lock()
            fits[n] = made
            lock.unlock()
        }
        return fits.compactMap { $0 }.sorted { $0.miss < $1.miss }
    }

    // A word to take off a picture before it is enlarged and to draw again afterwards.
    struct Mark {
        let shape: Shape
        let box: Box
        let ink: Color
        let area: R

        // The plate around the letters closes over them.
        func erase(_ picture: inout SkinPixels) {
            let (w, h) = (Int(area.width), Int(area.height))
            let cover = shape.cover(box, w, h)
            var hidden = Set<Int>()
            for y in 0..<h {
                for x in 0..<w where cover[y * w + x] > 0.04 {
                    for nx in max(0, x - 1)...min(w - 1, x + 1) {
                        hidden.insert((Int(area.minY) + y) * picture.width + Int(area.minX) + nx)
                    }
                }
            }
            let order = hidden.sorted()
            var known = Set<Int>()
            for round in 0..<200 {
                for i in order {
                    let (x, y) = (i % picture.width, i / picture.width)
                    var sum = SIMD3<Float>.zero
                    var count: Float = 0
                    for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                    where nx >= 0 && ny >= 0 && nx < picture.width && ny < picture.height {
                        let n = ny * picture.width + nx
                        guard !hidden.contains(n) || known.contains(n) else { continue }
                        sum += SIMD3(picture.values[n * 4], picture.values[n * 4 + 1], picture.values[n * 4 + 2])
                        count += 1
                    }
                    guard count > 0 else { continue }
                    for c in 0..<3 { picture.values[i * 4 + c] = sum[c] / count }
                    if round == 0 { known.insert(i) }
                }
            }
        }
        func draw(_ picture: inout SkinPixels, factor: Int) {
            let (w, h) = (Int(area.width), Int(area.height))
            let cover = shape.cover(box, w, h, factor: factor)
            for y in 0..<h * factor {
                for x in 0..<w * factor where cover[y * w * factor + x] > 0 {
                    let i = ((Int(area.minY) * factor + y) * picture.width + Int(area.minX) * factor + x) * 4
                    let share = cover[y * w * factor + x]
                    for c in 0..<3 {
                        picture.values[i + c] += (ink[c] - picture.values[i + c]) * share
                    }
                }
            }
        }
    }

    // Words nobody writes on these controls. A label that looks as much like one of them is not readable.
    private static let decoys = [
        "MIX", "WXM", "BAND", "HALT", "FILE", "SEEK", "TREBLE", "VOLUMES", "EXHIBITS", "MANHATTAN",
    ]
    private static let limit: Float = 0.75
    private static let fewest = 6

    static func read(_ labels: [Label], _ pictures: [String: SkinPixels]) -> (marks: [String: [Mark]], isRendered: Bool)
    {
        struct Found {
            var label: Label
            var patches: [Patch]
            var start: Box?
            var fits: [Fit]
        }
        var found = [Found]()
        for var label in labels {
            func cut() -> [Patch] {
                let area = label.area
                return label.files.compactMap { pictures[$0] }.map { picture in
                    Patch(
                        w: Int(area.width), h: Int(area.height),
                        colors: picture.cropped(
                            Int(area.minX), Int(area.minY), Int(area.width), Int(area.height)
                        ).colors.map { SIMD3($0.x, $0.y, $0.z) })
                }
            }
            var patches = cut()
            guard patches.count == label.files.count, !patches.isEmpty else { continue }
            var words = label.words
            var start: Box?
            if label.isIcon {
                start = Box(x0: 3, y0: 1.75, x1: 6.5, y1: 4)
            } else if label.isTitle {
                guard let title = readTitle(patches[0]) else { continue }
                words += title.words
                // The bar around a title would drown out how well the letters fit.
                let whole = R(0, 0, label.area.width, label.area.height)
                let close = R(
                    CGFloat(title.box.x0), CGFloat(title.box.y0), CGFloat(title.box.x1 - title.box.x0),
                    CGFloat(title.box.y1 - title.box.y0)
                ).insetBy(dx: -2.5, dy: -0.5).integral.intersection(whole)
                label.area = close.offsetBy(dx: label.area.minX, dy: label.area.minY)
                patches = cut()
                let (dx, dy) = (Float(close.minX), Float(close.minY))
                start = Box(
                    x0: title.box.x0 - dx, y0: title.box.y0 - dy, x1: title.box.x1 - dx,
                    y1: title.box.y1 - dy)
            }
            let length = (words.map(\.count).min() ?? 0) - 1...(words.map(\.count).max() ?? 0) + 1
            let others = label.isIcon ? [] : decoys.filter { length.contains($0.count) && !words.contains($0) }
            var fits = fit(patches, words: words + others, styles: label.isIcon ? [0] : nil, near: start)
            if label.isIcon {
                let wider = Box(x0: 2.5, y0: 0.5, x1: 6.5, y1: 3.5)
                fits = (fits + fit(patches, words: words, styles: [0], near: wider)).sorted { $0.miss < $1.miss }
            }
            guard let best = fits.first, best.miss < limit, words.contains(best.shape.word),
                label.isIcon || isSmoothed(patches, best)
            else { continue }
            found.append(
                Found(label: label, patches: patches, start: start, fits: fits.filter { words.contains($0.shape.word) }))
        }
        // One hand lettered the whole skin.
        for isTitle in [false, true] {
            let group = found.indices.filter { found[$0].label.isTitle == isTitle && !found[$0].label.isIcon }
            for row in Set(group.compactMap { found[$0].label.row }) {
                let members = group.filter { found[$0].label.row == row }
                let count = members.map { found[$0].label.words.count }.min() ?? 0
                func cost(_ n: Int) -> Float {
                    members.reduce(0) { sum, i in
                        let word = found[i].label.words[n]
                        return sum + (found[i].fits.first { $0.shape.word == word }?.miss ?? 2)
                    }
                }
                guard let form = (0..<count).min(by: { cost($0) < cost($1) }) else { continue }
                for i in members {
                    let word = found[i].label.words[form]
                    found[i].fits = found[i].fits.filter { $0.shape.word == word }
                }
            }
            let words = group.map { i in found[i].fits.first?.shape.word }
            func cost(_ style: Int) -> Float {
                zip(group, words).reduce(0) { sum, item in
                    sum + (found[item.0].fits.first { $0.style == style && $0.shape.word == item.1 }?.miss ?? 2)
                }
            }
            guard !group.isEmpty, let style = styles.indices.min(by: { cost($0) < cost($1) }) else { continue }
            for (i, word) in zip(group, words) {
                guard let word, let best = found[i].fits.first else { continue }
                let same = fit(found[i].patches, words: [word], styles: [style], near: best.box, slack: 0)
                found[i].fits = same.filter { $0.miss < best.miss * 1.5 } + [best]
            }
        }
        // A few lucky matches in a skin without smoothed labels are more likely icons.
        let plain = found.filter { !$0.label.isTitle && !$0.label.isIcon }
        if plain.count < fewest || found.filter(\.label.isIcon).count < 6 { found.removeAll(where: \.label.isIcon) }
        if plain.count < fewest {
            found.removeAll { !$0.label.isTitle && $0.fits[0].miss > limit / 2 }
        }
        // Labels side by side stand on one line.
        let lines = Dictionary(grouping: found.indices) { i in
            let area = found[i].label.area
            return "\(found[i].label.isTitle) \(area.minY) \(area.height)"
        }
        for line in lines.values where line.count > 2 {
            let tops = line.map { found[$0].fits[0].box.y0 }.sorted()
            let ends = line.map { found[$0].fits[0].box.y1 }.sorted()
            for i in line {
                found[i].fits[0].box.y0 = tops[tops.count / 2]
                found[i].fits[0].box.y1 = ends[ends.count / 2]
            }
        }
        var marks = [String: [Mark]]()
        for item in found {
            guard let fit = item.fits.first else { continue }
            for (file, ink) in zip(item.label.files, fit.inks) {
                marks[file, default: []].append(Mark(shape: fit.shape, box: fit.box, ink: ink, area: item.label.area))
            }
        }
        return (marks, plain.count >= fewest)
    }

    // Letters made of whole pixels are sharp already, and belong to the look of their skin.
    private static func isSmoothed(_ patches: [Patch], _ fit: Fit) -> Bool {
        var between = 0
        var solid = 0
        for (n, patch) in patches.enumerated() {
            for y in Int(fit.box.y0)..<min(patch.h, Int(fit.box.y1.rounded(.up))) {
                for x in Int(fit.box.x0)..<min(patch.w, Int(fit.box.x1.rounded(.up))) {
                    let plate = fit.plates[n].colors[y * patch.w + x]
                    let span = fit.inks[n] - plate
                    let length = simd_dot(span, span)
                    guard length > 0.01 else { continue }
                    let share = simd_dot(patch.colors[y * patch.w + x] - plate, span) / length
                    if share > 0.75 { solid += 1 } else if share > 0.25 { between += 1 }
                }
            }
        }
        return between > solid
    }

    // A title can say anything, so what the system reads is corrected to words that exist.
    private static func readTitle(_ patch: Patch) -> (words: [String], box: Box)? {
        var texts = Set<String>()
        var union: CGRect?
        for factor in [3, 4, 6] {
            for inverted in [false, true] {
                guard let image = enlarged(patch, factor, inverted) else { continue }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                request.recognitionLanguages = ["en-US"]
                try? VNImageRequestHandler(cgImage: image).perform([request])
                let parts = (request.results ?? []).filter { $0.boundingBox.height < 0.7 }
                    .sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                var text = ""
                var end: CGFloat?
                for part in parts {
                    guard let read = part.topCandidates(1).first?.string else { continue }
                    let box = part.boundingBox
                    if let end, (box.minX - end) * CGFloat(patch.w) > 1.2 { text += " " }
                    text += read.uppercased()
                    end = box.maxX
                    union = union?.union(box) ?? box
                }
                if text.count > 2 { texts.insert(text) }
            }
        }
        guard let union else { return nil }
        let checker = NSSpellChecker.shared
        func corrections(_ word: String) -> [String] {
            let range = NSRange(location: 0, length: (word as NSString).length)
            let isWord =
                checker.checkSpelling(
                    of: word.lowercased(), startingAt: 0, language: "en", wrap: false,
                    inSpellDocumentWithTag: 0, wordCount: nil).length == 0
            let guesses = checker.guesses(
                forWordRange: range, in: word.lowercased(), language: "en", inSpellDocumentWithTag: 0)
            let close = (guesses ?? []).map { $0.uppercased() }
                .filter { abs($0.count - word.count) < 2 && !$0.contains(" ") }
            return isWord ? [word] : Array(close.prefix(6))
        }
        var words = Set<String>()
        for text in texts {
            var lines = [""]
            for word in text.split(separator: " ").prefix(12) {
                let choices = corrections(String(word))
                lines = Array(
                    lines.flatMap { line in choices.map { line.isEmpty ? $0 : line + " " + $0 } }.prefix(24))
            }
            words.formUnion(lines.filter { !$0.isEmpty })
        }
        let (w, h) = (CGFloat(patch.w), CGFloat(patch.h))
        return (
            words.sorted(),
            Box(
                x0: Float(union.minX * w), y0: Float((1 - union.maxY) * h), x1: Float(union.maxX * w),
                y1: Float((1 - union.minY) * h))
        )
    }
    private static func enlarged(_ patch: Patch, _ factor: Int, _ inverted: Bool) -> CGImage? {
        var picture = SkinPixels(patch.w, patch.h)
        for (i, color) in patch.colors.enumerated() {
            for c in 0..<3 { picture.values[i * 4 + c] = inverted ? 1 - color[c] : color[c] }
            picture.values[i * 4 + 3] = 1
        }
        guard let image = picture.image,
            let context = CGContext(
                data: nil, width: patch.w * factor, height: patch.h * factor, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: R(0, 0, CGFloat(patch.w * factor), CGFloat(patch.h * factor)))
        return context.makeImage()
    }
}
