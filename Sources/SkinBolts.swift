import Foundation
import simd

// Finds the little dark bolt a skin repeats in its corners, two or three pixels wide, so that it can be
// taken off before the picture is enlarged and drawn again with a rim, a round head and a shadow.
struct SkinBolts {
    typealias Spot = (file: String, x: Int, y: Int)

    struct Mark {
        // The top left pixel of the square the bolt was found in.
        let x: Int
        let y: Int
        let strength: Float
        // The frame of a sheet it belongs to, as rows of the sheet.
        let rows: Range<Int>
    }

    private static let side = 4
    private static let least = 10
    private let shape: [Float]
    private let center: SIMD2<Float>
    private(set) var marks: [String: [Mark]] = [:]

    private struct Window {
        let x: Int
        let y: Int
        let values: [Float]
        let size: Float
        let plate: Float
        // How much darker than the plate the darkest pixel is.
        let drop: Float

        init?(_ gray: [Float], _ width: Int, _ x: Int, _ y: Int) {
            var values = [Float]()
            for row in 0..<side { values += gray[(y + row) * width + x..<(y + row) * width + x + side] }
            self.init(values, x, y)
        }
        init?(_ values: [Float], _ x: Int = 0, _ y: Int = 0) {
            let mean = values.reduce(0, +) / Float(values.count)
            let level = values.map { $0 - mean }
            size = level.reduce(0) { $0 + $1 * $1 }.squareRoot()
            guard size > 0.03 else { return nil }
            plate = values.sorted().suffix(4).reduce(0, +) / 4
            drop = 1 - values.min()! / max(0.01, plate)
            self.values = level.map { [size] in $0 / size }
            (self.x, self.y) = (x, y)
        }
        func likeness(_ other: Window) -> Float { zip(values, other.values).reduce(0) { $0 + $1.0 * $1.1 } }

        // Dark in the middle and light on all four sides.
        var isIsland: Bool {
            let depth = SkinBolts.depth(values)
            guard let peak = depth.max(), peak * size > 0.03 else { return false }
            let middle = max(depth[5], depth[6], depth[9], depth[10])
            let edges = [[0, 1, 2, 3], [12, 13, 14, 15], [0, 4, 8, 12], [3, 7, 11, 15]].map { $0.map { depth[$0] } }
            return middle == peak
                && edges.allSatisfy { $0.reduce(0, +) < peak * 1.44 && $0.allSatisfy { $0 < peak * 0.7 } }
        }
    }
    // What is left of a square once its average and its slope are gone, so a bolt in a shadow looks like any other.
    private static func flat(_ values: [Float]) -> [Float] {
        var (mean, across, down) = (Float(0), Float(0), Float(0))
        for (i, value) in values.enumerated() {
            mean += value / 16
            across += value * (Float(i % 4) - 1.5) / 20
            down += value * (Float(i / 4) - 1.5) / 20
        }
        return values.enumerated().map { i, value in
            value - mean - across * (Float(i % 4) - 1.5) - down * (Float(i / 4) - 1.5)
        }
    }
    private static func depth(_ values: [Float]) -> [Float] {
        let plate = values.sorted().suffix(4).reduce(0, +) / 4
        return values.map { max(0, plate - $0) }
    }

    init?(_ pictures: [String: SkinPixels], backdrops: [String: Spot], frames: [String: Int]) {
        var windows = [String: [Window]]()
        for (file, picture) in pictures where picture.width > Self.side && picture.height > Self.side {
            let gray = picture.colors.map { $0.x * 0.3 + $0.y * 0.59 + $0.z * 0.11 }
            var found = [Window]()
            for y in 0...picture.height - Self.side {
                for x in 0...picture.width - Self.side {
                    if let window = Window(gray, picture.width, x, y) { found.append(window) }
                }
            }
            windows[file] = found
        }
        let own = windows.filter { backdrops[$0.key] == nil }
        let islands = own.sorted { $0.key < $1.key }.flatMap { $0.value.filter(\.isIsland) }
        func alike(_ window: Window) -> [Window] {
            islands.filter {
                $0.size > window.size * 0.5 && $0.size < window.size * 2 && $0.likeness(window) > 0.9
            }
        }
        guard islands.count < 6000,
            var model = islands.max(by: { alike($0).count < alike($1).count })
        else { return nil }
        for _ in 0..<3 {
            let group = alike(model)
            guard group.count >= Self.least else { return nil }
            let middle = (0..<16).map { i in
                group.map { ($0.values[i] * $0.size) / $0.plate }.sorted()[group.count / 2]
            }
            let plate = group.map(\.plate).sorted()[group.count / 2]
            guard let next = Window(middle.map { ($0 + 1) * plate }) else { return nil }
            model = next
        }
        let depth = Self.depth(model.values.map { [size = model.size] in $0 * size })
        shape = depth
        center = Self.center(depth)

        let ideal = Self.flat(depth)
        let power = ideal.reduce(0) { $0 + $1 * $1 }
        let usual = 1 / model.plate
        for (file, all) in own {
            let fits = all.compactMap { window -> (window: Window, fit: Float, strength: Float)? in
                let level = Self.flat(window.values).map { $0 * window.size }
                let shared = -zip(level, ideal).reduce(Float(0)) { $0 + $1.0 * $1.1 }
                let whole = level.reduce(0) { $0 + $1 * $1 }
                guard whole > 0, shared > 0 else { return nil }
                let strength = shared / power / window.plate / usual
                guard strength > 0.4, strength < 1.7 else { return nil }
                return (window, shared / (whole * power).squareRoot(), strength)
            }.sorted { $0.fit > $1.fit }
            var taken = [(window: Window, fit: Float, strength: Float)]()
            // Weaker ones count when they line up with the ones already found.
            for (least, lines) in [(Float(0.865), 0), (0.82, 1), (0.6, 2)] {
                let (columns, rows) = (Set(taken.map(\.window.x)), Set(taken.map(\.window.y)))
                for next in fits {
                    // A slope only comes from a shadow, and a shadow makes the plate darker.
                    let like = next.window.likeness(model)
                    let isShaded = next.window.plate < model.plate * 0.95
                    let isAlike =
                        lines == 2
                        ? max(next.fit, like) > least && next.window.drop < model.drop * 2
                        : next.fit > least && next.window.drop < model.drop * 1.5 && (isShaded || like > 0.75)
                    guard isAlike else { continue }
                    let (x, y) = (next.window.x, next.window.y)
                    guard (columns.contains(x) ? 1 : 0) + (rows.contains(y) ? 1 : 0) >= lines,
                        taken.allSatisfy({ max(abs($0.window.x - x), abs($0.window.y - y)) > 2 })
                    else { continue }
                    taken.append(next)
                }
            }
            marks[file] = taken.map {
                Mark(
                    x: $0.window.x, y: $0.window.y, strength: min(1.3, max(0.7, $0.strength)),
                    rows: 0..<pictures[file]!.height)
            }
        }
        for (file, spot) in backdrops {
            guard let picture = pictures[file], let under = pictures[spot.file] else { continue }
            let height = frames[file] ?? picture.height
            let tops = stride(from: 0, through: picture.height - height, by: height)
            marks[file] = tops.flatMap { top in (marks[spot.file] ?? []).compactMap { mark in
                let (x, y) = (mark.x - spot.x, mark.y - spot.y)
                var difference: Float = 0
                var count: Float = 0
                for py in max(0, y)..<max(max(0, y), min(height, y + Self.side)) {
                    for px in max(0, x)..<max(max(0, x), min(picture.width, x + Self.side)) {
                        let (a, b) = (((py + top) * picture.width + px) * 4, ((py + spot.y) * under.width + px + spot.x) * 4)
                        for c in 0..<3 { difference += abs(picture.values[a + c] - under.values[b + c]) }
                        count += 3
                    }
                }
                guard count > 0, difference / count < 0.03 else { return nil }
                return Mark(x: x, y: y + top, strength: mark.strength, rows: top..<top + height)
            } }
        }
    }

    private static let radius: Float = 1.15
    private static let lamp = SIMD2<Float>(0.45, 0.5)

    private static func center(_ depth: [Float]) -> SIMD2<Float> {
        func disk(_ center: SIMD2<Float>, _ radius: Float) -> [Float] {
            (0..<16).map { i in
                var inside: Float = 0
                for n in 0..<64 {
                    let point = SIMD2(Float(i % 4) + (Float(n % 8) + 0.5) / 8, Float(i / 4) + (Float(n / 8) + 0.5) / 8)
                    if simd_distance(point, center) < radius { inside += 1 / 64 }
                }
                return inside
            }
        }
        var best = (miss: Float.infinity, center: SIMD2<Float>(2, 2))
        for y in stride(from: Float(1.5), through: 2.5, by: 0.25) {
            for x in stride(from: Float(1.5), through: 2.5, by: 0.25) {
                let head = disk(SIMD2(x, y), radius)
                let shade = zip(disk(SIMD2(x, y) + lamp, radius + 0.35), head).map { max(0, $0 - $1) }
                let (hh, ss) = (head.reduce(0) { $0 + $1 * $1 }, shade.reduce(0) { $0 + $1 * $1 })
                let hs = zip(head, shade).reduce(Float(0)) { $0 + $1.0 * $1.1 }
                let hd = zip(head, depth).reduce(Float(0)) { $0 + $1.0 * $1.1 }
                let sd = zip(shade, depth).reduce(Float(0)) { $0 + $1.0 * $1.1 }
                let whole = max(1e-6, hh * ss - hs * hs)
                let (h, s) = (max(0, (hd * ss - sd * hs) / whole), max(0, (sd * hh - hd * hs) / whole))
                let miss = (0..<16).reduce(Float(0)) {
                    let d = depth[$1] - head[$1] * h - shade[$1] * s
                    return $0 + d * d
                }
                if miss < best.miss { best = (miss, SIMD2(x, y)) }
            }
        }
        return best.center
    }

    func erase(_ picture: inout SkinPixels, _ file: String) {
        let ideal = Self.flat(shape)
        let power = ideal.reduce(0) { $0 + $1 * $1 }
        for mark in marks[file] ?? [] {
            let places = shape.indices.compactMap { i -> (at: Int, depth: Float)? in
                let (x, y) = (mark.x + i % Self.side, mark.y + i / Self.side)
                guard x >= 0, x < picture.width, mark.rows.contains(y) else { return nil }
                return ((y * picture.width + x) * 4, shape[i])
            }
            let isWhole = places.count == shape.count
            for c in 0..<3 {
                var amount = mark.strength
                if isWhole {
                    let shared = zip(places, ideal).reduce(Float(0)) { $0 - picture.values[$1.0.at + c] * $1.1 }
                    amount = max(0, shared / power)
                }
                for place in places {
                    picture.values[place.at + c] = min(1, picture.values[place.at + c] + place.depth * amount)
                }
            }
        }
    }

    func draw(_ picture: inout SkinPixels, _ file: String, factor: Int) {
        let (rim, wall, samples) = (Float(0.6), Float(0.28), 8)
        let reach = Self.side + 2
        for mark in marks[file] ?? [] {
            for row in 0..<reach * factor {
                for column in 0..<reach * factor {
                    let (px, py) = ((mark.x - 1) * factor + column, (mark.y - 1) * factor + row)
                    guard px >= 0, px < picture.width, py >= mark.rows.lowerBound * factor,
                        py < mark.rows.upperBound * factor
                    else { continue }
                    var tone: Float = 0
                    var glint: Float = 0
                    for n in 0..<samples * samples {
                        let step = SIMD2(Float(n % samples) + 0.5, Float(n / samples) + 0.5) / Float(samples)
                        let point = (SIMD2(Float(column), Float(row)) + step) / Float(factor) - 1 - center
                        let far = simd_length(point)
                        if far > Self.radius {
                            let shade = (Self.radius + 0.35 - simd_length(point - Self.lamp)) / 0.9 + 0.5
                            tone += 1 - min(1, max(0, shade)) * 0.35 * mark.strength
                        } else if far > Self.radius - wall {
                            tone += 1 - min(0.8, rim * mark.strength)
                        } else {
                            tone += 0.8 - (point.x + point.y) / Self.radius * 0.173
                            if simd_length(point + Self.radius * 0.3) < 0.2 { glint += 0.6 }
                        }
                    }
                    let count = Float(samples * samples)
                    (tone, glint) = (tone / count, glint / count)
                    let at = (py * picture.width + px) * 4
                    for c in 0..<3 {
                        let plate = picture.values[at + c]
                        picture.values[at + c] =
                            min(1, plate * tone) * (1 - glint) + (plate + (1 - plate) * 0.75) * glint
                    }
                }
            }
        }
    }
}
