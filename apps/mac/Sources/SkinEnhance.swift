import AppKit
import MetalPerformanceShadersGraph

// Red, green, blue and alpha from 0 to 1. Colors are not multiplied by alpha.
struct SkinPixels {
    let width: Int
    let height: Int
    var values: [Float]

    init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
        values = [Float](repeating: 0, count: width * height * 4)
    }
    init(_ image: CGImage) {
        self.init(image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: values.count)
        bytes.withUnsafeMutableBytes {
            Self.context($0.baseAddress, width, height)?.draw(
                image, in: R(0, 0, CGFloat(width), CGFloat(height)))
        }
        for i in stride(from: 0, to: values.count, by: 4) where bytes[i + 3] > 0 {
            let alpha = Float(bytes[i + 3])
            for c in 0..<3 { values[i + c] = min(1, Float(bytes[i + c]) / alpha) }
            values[i + 3] = alpha / 255
        }
    }
    var image: CGImage? {
        var bytes = [UInt8](repeating: 0, count: values.count)
        for i in stride(from: 0, to: values.count, by: 4) {
            let alpha = min(1, max(0, values[i + 3]))
            for c in 0..<3 { bytes[i + c] = UInt8(min(1, max(0, values[i + c])) * alpha * 255 + 0.5) }
            bytes[i + 3] = UInt8(alpha * 255 + 0.5)
        }
        return bytes.withUnsafeMutableBytes { Self.context($0.baseAddress, width, height)?.makeImage() }
    }
    private static func context(_ data: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
        CGContext(
            data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    func cropped(_ x: Int, _ y: Int, _ width: Int, _ height: Int) -> SkinPixels {
        var part = SkinPixels(width, height)
        for row in 0..<height {
            let from = ((y + row) * self.width + x) * 4
            part.values.replaceSubrange(
                row * width * 4..<(row + 1) * width * 4, with: values[from..<from + width * 4])
        }
        return part
    }
    func surrounded(by picture: SkinPixels, _ x: Int, _ y: Int, _ border: Int) -> SkinPixels {
        var result = SkinPixels(width + border * 2, height + border * 2)
        for row in 0..<result.height {
            let fromY = min(picture.height - 1, max(0, y + row - border))
            for column in 0..<result.width {
                let from = (fromY * picture.width + min(picture.width - 1, max(0, x + column - border))) * 4
                for c in 0..<4 { result.values[(row * result.width + column) * 4 + c] = picture.values[from + c] }
            }
        }
        result.paste(self, border, border)
        return result
    }
    mutating func paste(_ part: SkinPixels, _ x: Int, _ y: Int) {
        for row in 0..<part.height {
            let to = ((y + row) * width + x) * 4
            values.replaceSubrange(
                to..<to + part.width * 4,
                with: part.values[row * part.width * 4..<(row + 1) * part.width * 4])
        }
    }
    mutating func cut(_ outline: CGPath, factor: Int) {
        var cover = [UInt8](repeating: 0, count: width * height)
        cover.withUnsafeMutableBytes {
            let context = CGContext(
                data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.scaleBy(x: CGFloat(factor), y: CGFloat(factor))
            context?.setFillColor(gray: 1, alpha: 1)
            context?.addPath(outline)
            context?.fillPath()
        }
        for i in cover.indices { values[i * 4 + 3] = Float(cover[i]) / 255 }
    }
    mutating func hide(_ clear: [Bool], factor: Int) {
        for i in 0..<width * height where clear[i / width / factor * (width / factor) + i % width / factor] {
            values[i * 4 + 3] = 0
        }
    }
    var colors: [SIMD4<Float>] {
        stride(from: 0, to: values.count, by: 4).map {
            SIMD4(values[$0], values[$0 + 1], values[$0 + 2], values[$0 + 3])
        }
    }
    var isSolid: Bool { stride(from: 3, to: values.count, by: 4).allSatisfy { values[$0] == 1 } }

    // Clear pixels take the color beside them, so no dark rim grows around a cut-out shape.
    func bled() -> SkinPixels {
        guard !isSolid else { return self }
        var result = self
        var known = stride(from: 3, to: values.count, by: 4).map { values[$0] > 0 }
        for _ in 0..<4 {
            let before = known
            let source = result.values
            for y in 0..<height {
                for x in 0..<width where !before[y * width + x] {
                    var sum = SIMD3<Float>.zero
                    var count: Float = 0
                    for ny in max(0, y - 1)...min(height - 1, y + 1) {
                        for nx in max(0, x - 1)...min(width - 1, x + 1) where before[ny * width + nx] {
                            let i = (ny * width + nx) * 4
                            sum += SIMD3(source[i], source[i + 1], source[i + 2])
                            count += 1
                        }
                    }
                    guard count > 0 else { continue }
                    let i = (y * width + x) * 4
                    for c in 0..<3 { result.values[i + c] = sum[c] / count }
                    known[y * width + x] = true
                }
            }
        }
        return result
    }
    func halved(_ factor: Int) -> SkinPixels {
        var result = SkinPixels(width / factor, height / factor)
        let share = 1 / Float(factor * factor)
        for y in 0..<result.height {
            for x in 0..<result.width {
                var sum = SIMD4<Float>.zero
                for ny in y * factor..<(y + 1) * factor {
                    for nx in x * factor..<(x + 1) * factor {
                        let i = (ny * width + nx) * 4
                        sum += SIMD4(values[i], values[i + 1], values[i + 2], values[i + 3])
                    }
                }
                for c in 0..<4 { result.values[(y * result.width + x) * 4 + c] = sum[c] * share }
            }
        }
        return result
    }
}

// Enlarges the artwork of an old skin while it is installed.
enum SkinEnhancer {
    static let isEnabled = true
    static let factor = 4

    struct Piece {
        var pixels: SkinPixels
        var wraps = false
        var letters = false
    }

    static func enlarge(_ pieces: [Piece]) -> [SkinPixels] {
        var results: [SkinPixels?] = SkinNetwork.shared?.enlarge(pieces) ?? pieces.map { _ in nil }
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: pieces.count) { i in
            let source = pieces[i].pixels.bled()
            lock.lock()
            var made = results[i]
            results[i] = nil
            lock.unlock()
            if made == nil {
                made = redraw(source)
            } else if pieces[i].letters {
                ink(&made!, source)
            } else {
                settle(&made!, source, wraps: pieces[i].wraps)
            }
            lock.lock()
            results[i] = made
            lock.unlock()
        }
        return results.map { $0! }
    }

    // The network washes small smoothed letters into their background. Here each pixel between the two
    // moves to the nearer one. Other colors nearby mean that this is no lettering.
    private static func ink(_ large: inout SkinPixels, _ source: SkinPixels) {
        let (w, h) = (source.width, source.height)
        let colors = source.colors
        let smoothed = findSmoothed(colors, w, h)
        guard smoothed.contains(true) else { return }
        func count(_ marks: [Bool], _ x: Int, _ y: Int, _ reach: Int) -> Int {
            var sum = 0
            for ny in max(0, y - reach)...min(h - 1, y + reach) {
                for nx in max(0, x - reach)...min(w - 1, x + reach) where marks[ny * w + nx] { sum += 1 }
            }
            return sum
        }
        let dense = smoothed.indices.map { count(smoothed, $0 % w, $0 / w, 2) >= 8 }
        let lettering = dense.indices.map { count(dense, $0 % w, $0 / w, 1) > 0 ? Float(1) : 0 }
        let (width, height) = (large.width, large.height)
        let before = large.colors
        let reach = 6
        var disc: [(x: Int, y: Int)] = []
        for y in -reach...reach {
            for x in -reach...reach where x * x + y * y <= reach * reach + 1 { disc.append((x, y)) }
        }
        func ramp(_ value: Float) -> Float { min(1, max(0, value)) }
        for y in 0..<height {
            let (y0, y1, ty) = between(y, h)
            for x in 0..<width {
                let (x0, x1, tx) = between(x, w)
                let top: Float = simd_mix(lettering[y0 * w + x0], lettering[y0 * w + x1], tx)
                let low: Float = simd_mix(lettering[y1 * w + x0], lettering[y1 * w + x1], tx)
                var amount: Float = simd_mix(top, low, ty)
                guard amount > 0 else { continue }
                let near: [Color] = disc.map { step in
                    let row = min(height - 1, max(0, y + step.y))
                    return before[row * width + min(width - 1, max(0, x + step.x))]
                }
                let lights: [Float] = near.map(light)
                let (least, most) = (lights.min()!, lights.max()!)
                amount *= ramp((most - least - 0.12) / 0.12)
                guard amount > 0 else { continue }
                var (dark, bright) = (Color.zero, Color.zero)
                var (darks, brights) = (Float(0), Float(0))
                for (color, value) in zip(near, lights) {
                    let place: Float = (value - least) / (most - least)
                    let a: Float = ramp((0.35 - place) / 0.15)
                    let b: Float = ramp((place - 0.7) / 0.15)
                    dark += color * a
                    darks += a
                    bright += color * b
                    brights += b
                }
                dark /= darks
                bright /= brights
                let span = bright - dark
                let length = max(0.0001, simd_dot(span, span))
                func stray(_ color: Color) -> Float {
                    let along: Float = ramp(simd_dot(color - dark, span) / length)
                    return simd_abs(color - (dark + span * along)).max()
                }
                amount *= ramp((0.2 - near.map(stray).max()!) / 0.06)
                let color = before[y * width + x]
                let t: Float = simd_dot(color - dark, span) / length
                amount *= ramp(min(t, 1 - t) / 0.08)
                guard amount > 0 else { continue }
                let clean: Color = dark + span * ramp(0.5 + (t - 0.5) * 6)
                let result = color + (clean - color) * amount
                for c in 0..<4 { large.values[(y * width + x) * 4 + c] = result[c] }
            }
        }
    }

    // The network drifts in brightness. Bring each area back to the color it had.
    private static func settle(_ large: inout SkinPixels, _ source: SkinPixels, wraps: Bool) {
        let small = large.halved(factor)
        let (w, h) = (source.width, source.height)
        var error = SkinPixels(w, h)
        for i in error.values.indices { error.values[i] = source.values[i] - small.values[i] }
        func soften(_ step: Int, _ length: Int, _ lines: Int, _ next: Int) {
            let from = error.values
            let kernel: [Float] = [0.0625, 0.25, 0.375, 0.25, 0.0625]
            for line in 0..<lines {
                for i in 0..<length {
                    for c in 0..<3 {
                        var sum: Float = 0
                        for k in -2...2 {
                            let at = wraps ? (i + k + 2 * length) % length : min(length - 1, max(0, i + k))
                            sum += kernel[k + 2] * from[(line * next + at * step) * 4 + c]
                        }
                        error.values[(line * next + i * step) * 4 + c] = sum
                    }
                }
            }
        }
        soften(1, w, h, w)
        soften(w, h, w, 1)
        let (width, height) = (large.width, large.height)
        for y in 0..<height {
            let (y0, y1, ty) = between(y, h)
            for x in 0..<width {
                let (x0, x1, tx) = between(x, w)
                let i = (y * width + x) * 4
                for c in 0..<3 {
                    let top =
                        error.values[(y0 * w + x0) * 4 + c] * (1 - tx) + error.values[(y0 * w + x1) * 4 + c]
                        * tx
                    let low =
                        error.values[(y1 * w + x0) * 4 + c] * (1 - tx) + error.values[(y1 * w + x1) * 4 + c]
                        * tx
                    large.values[i + c] += top * (1 - ty) + low * ty
                }
            }
        }
    }
    private static func between(_ i: Int, _ length: Int) -> (Int, Int, Float) {
        let at = (Float(i) + 0.5) / Float(factor) - 0.5
        let low = min(length - 1, max(0, Int(at.rounded(.down))))
        return (low, min(length - 1, low + 1), min(1, max(0, at - Float(low))))
    }

    private typealias Color = SIMD4<Float>
    private static let same: Float = 0.06

    private static func light(_ c: Color) -> Float { c.x * 0.3 + c.y * 0.55 + c.z * 0.15 + c.w }
    private static func gap(_ a: Color, _ b: Color) -> Float {
        let d = simd_abs(a - b)
        let color = max(d.x * 0.3 + d.y * 0.55 + d.z * 0.15, max(d.x, d.y, d.z) / 2)
        return min(1, color * min(1, a.w + b.w) + d.w)
    }
    private static func alike(_ a: Color, _ b: Color) -> Bool { gap(a, b) <= same }

    // Where the artist smoothed an edge by hand, a pixel lies between the colors on both sides.
    // Long runs of such pixels are bevels, which stay as they are.
    private static func findSmoothed(_ colors: [Color], _ w: Int, _ h: Int) -> [Bool] {
        let longest = 8
        func at(_ x: Int, _ y: Int) -> Color { colors[min(h - 1, max(0, y)) * w + min(w - 1, max(0, x))] }
        func isBetween(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Bool {
            let (e, a, b) = (at(x, y), at(x - dx, y - dy), at(x + dx, y + dy))
            let (p, q) = (gap(e, a), gap(e, b))
            guard p > 0.1, q > 0.1, p + q < gap(a, b) * 1.15 else { return false }
            var run = 1
            for way in [-1, 1] {
                var (nx, ny) = (x + dy * way, y + dx * way)
                while run <= longest, (0..<w).contains(nx), (0..<h).contains(ny), gap(e, at(nx, ny)) <= 0.1 {
                    run += 1
                    nx += dy * way
                    ny += dx * way
                }
            }
            return run <= longest
        }
        return (0..<w * h).map { isBetween($0 % w, $0 / w, 1, 0) || isBetween($0 % w, $0 / w, 0, 1) }
    }

    // How much of each new pixel lies past a line that cuts off the lower right corner.
    private static func cut(_ isPast: (Float, Float) -> Bool) -> [Float] {
        let fine = factor * 8
        var share = [Float](repeating: 0, count: factor * factor)
        for y in 0..<fine {
            for x in 0..<fine where isPast((Float(x) + 0.5) / Float(fine), (Float(y) + 0.5) / Float(fine)) {
                share[y / 8 * factor + x / 8] += 1 / 64
            }
        }
        return share
    }
    private static let slanted = cut { $0 + $1 > 1.5 }
    private static let shallow = cut { $0 / 2 + $1 > 1 }
    private static let steep = cut { $0 + $1 / 2 > 1 }

    // Draws hard edges at the new size. Straight edges stay exact, stair steps become clean
    // diagonals and only colors that are nearly the same blend.
    static func redraw(_ source: SkinPixels) -> SkinPixels {
        let (w, h) = (source.width, source.height)
        var result = SkinPixels(w * factor, h * factor)
        let colors = source.colors
        let smoothed = findSmoothed(colors, w, h)
        result.values.withUnsafeMutableBufferPointer { to in
            let output = to
            DispatchQueue.concurrentPerform(iterations: h) { y in
                var cell = [Color](repeating: .zero, count: factor * factor)
                for x in 0..<w {
                    func at(_ dx: Int, _ dy: Int) -> Color {
                        colors[min(h - 1, max(0, y + dy)) * w + min(w - 1, max(0, x + dx))]
                    }
                    shade(&cell, at)
                    let isSmoothed = smoothed[y * w + x]
                    var isBeside = false
                    for ny in max(0, y - 1)...min(h - 1, y + 1) {
                        for nx in max(0, x - 1)...min(w - 1, x + 1) where smoothed[ny * w + nx] {
                            isBeside = true
                        }
                    }
                    if isBeside {
                        contour(&cell, isSmoothed, at)
                    } else {
                        cutCorners(&cell, at)
                    }
                    for sy in 0..<factor {
                        for sx in 0..<factor {
                            let i = ((y * factor + sy) * w * factor + x * factor + sx) * 4
                            for c in 0..<4 { output[i + c] = cell[sy * factor + sx][c] }
                        }
                    }
                }
            }
        }
        return result
    }

    private static func shade(_ cell: inout [Color], _ at: (Int, Int) -> Color) {
        let e = at(0, 0)
        func near(_ dx: Int, _ dy: Int) -> Color {
            let c = at(dx, dy)
            return e + (c - e) * min(1, max(0, (2 * same - gap(e, c)) / same))
        }
        for (dx, dy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] {
            let (across, down, corner) = (near(dx, 0), near(0, dy), near(dx, dy))
            for sy in 0..<factor / 2 {
                for sx in 0..<factor / 2 {
                    let tx = (Float(sx) + 0.5) / Float(factor)
                    let ty = (Float(sy) + 0.5) / Float(factor)
                    let column = dx < 0 ? factor / 2 - 1 - sx : factor / 2 + sx
                    let row = dy < 0 ? factor / 2 - 1 - sy : factor / 2 + sy
                    let top = e * (1 - tx) + across * tx
                    let low = down * (1 - tx) + corner * tx
                    cell[row * factor + column] = top * (1 - ty) + low * ty
                }
            }
        }
    }

    // Compares both diagonals around each corner. If the edge runs across it, the corner takes the
    // color on the other side. A corner that is square on purpose stays square.
    private static func cutCorners(_ cell: inout [Color], _ at: (Int, Int) -> Color) {
        let e = at(0, 0)
        let base = cell
        var most = [Float](repeating: 0, count: cell.count)
        for turn in 0..<4 {
            func n(_ dx: Int, _ dy: Int) -> Color {
                switch turn {
                case 0: return at(dx, dy)
                case 1: return at(-dy, dx)
                case 2: return at(-dx, -dy)
                default: return at(dy, -dx)
                }
            }
            let (right, below) = (n(1, 0), n(0, 1))
            guard !alike(e, right), !alike(e, below) else { continue }
            let (above, left, corner) = (n(0, -1), n(-1, 0), n(1, 1))
            let (upper, lower) = (n(1, -1), n(-1, 1))
            let (right2, rightLow, below2, belowRight) = (n(2, 0), n(2, 1), n(0, 2), n(1, 2))
            let along =
                gap(e, upper) + gap(e, lower) + gap(corner, below2) + gap(corner, right2)
                + 4 * gap(below, right)
            let across =
                gap(below, left) + gap(below, belowRight) + gap(right, rightLow) + gap(right, above)
                + 4 * gap(e, corner)
            guard along < across else { continue }
            let isStep =
                alike(e, upper) || alike(e, lower)
                || (!alike(right, above) && !alike(right, upper))
                || (!alike(below, left) && !alike(below, lower))
                || (alike(e, corner)
                    && ((!alike(right, right2) && !alike(right, rightLow))
                        || (!alike(below, below2) && !alike(below, belowRight))))
            guard isStep else { continue }
            let (flat, tall) = (gap(right, lower), gap(below, upper))
            let isShallow = 2 * flat <= tall && !alike(e, lower) && !alike(left, lower)
            let isSteep = flat >= 2 * tall && !alike(e, upper) && !alike(above, upper)
            let ink = gap(e, right) <= gap(e, below) ? right : below
            let last = factor - 1
            for sy in 0..<factor {
                for sx in 0..<factor {
                    let i = sy * factor + sx
                    let share = max(slanted[i], isShallow ? shallow[i] : 0, isSteep ? steep[i] : 0)
                    let place: Int
                    switch turn {
                    case 0: place = i
                    case 1: place = sx * factor + last - sy
                    case 2: place = (last - sy) * factor + last - sx
                    default: place = (last - sx) * factor + sy
                    }
                    guard share > most[place] else { continue }
                    most[place] = share
                    cell[place] = base[place] + (ink - base[place]) * share
                }
            }
        }
    }

    // A smoothed edge already says where the real line runs between its pixels.
    private static func contour(_ cell: inout [Color], _ isSmoothed: Bool, _ at: (Int, Int) -> Color) {
        let e = at(0, 0)
        var (dark, bright, far) = (e, e, e)
        for dy in -1...1 {
            for dx in -1...1 {
                let c = at(dx, dy)
                if light(c) < light(dark) { dark = c }
                if light(c) > light(bright) { bright = c }
                if gap(e, c) > gap(e, far) { far = c }
            }
        }
        let from = isSmoothed ? dark : e
        let to = isSmoothed ? bright : far
        let span = to - from
        for sy in 0..<factor {
            let (dy, wy) = curves[sy]
            for sx in 0..<factor {
                let (dx, wx) = curves[sx]
                var value = Color.zero
                for j in 0..<4 {
                    for i in 0..<4 { value += at(dx + i - 1, dy + j - 1) * (wx[i] * wy[j]) }
                }
                let t = simd_dot(value - from, span) / max(0.0001, simd_dot(span, span))
                let share = min(1, max(0, 0.5 + (t - 0.5) * 3))
                let i = sy * factor + sx
                let base = isSmoothed ? from : cell[i]
                cell[i] = base + (to - base) * share
            }
        }
    }
    private static let curves = (0..<factor).map { step -> (shift: Int, weights: SIMD4<Float>) in
        let at = (Float(step) + 0.5) / Float(factor) - 0.5
        let shift = at < 0 ? -1 : 0
        let t = at - Float(shift)
        return (
            shift,
            SIMD4(
                ((2 - t) * t - 1) * t / 2, ((3 * t - 5) * t * t + 2) / 2,
                ((4 - 3 * t) * t + 1) * t / 2, (t - 1) * t * t / 2)
        )
    }
}

// The network is Real-ESRGAN's RealESRGAN_x4plus_anime_6B, see Assets/Real-ESRGAN-License.txt, trained further on
// generated player artwork and on the skins of the Winamp Skin Museum.
// The file is LZMA with its layers in order: a 16 bit scale for each output, 8 bit weights, then 16 bit biases.
// Every run uses one tile size, since the graph compiles again for each new one and gives wrong pixels for very
// large ones.
final class SkinNetwork {
    static let shared = SkinNetwork()
    private static let side = 256
    private static let margin = 16
    private let graph = MPSGraph()
    private let input: MPSGraphTensor
    private let output: MPSGraphTensor
    private let queue: MTLCommandQueue
    private let device: MPSGraphDevice

    private init?() {
        guard let url = Bundle.main.url(forResource: "SkinEnhancer", withExtension: "bin"),
            let packed = NSData(contentsOf: url), let data = try? packed.decompressed(using: .lzma) as Data,
            let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue(), data.count == 4_479_116
        else { return nil }
        self.queue = queue
        device = MPSGraphDevice(mtlDevice: gpu)
        let graph = self.graph
        var at = 0
        func take(_ shape: [Int], _ type: MPSDataType = .float16) -> MPSGraphTensor {
            let size = shape.reduce(type == .int8 ? 1 : 2, *)
            defer { at += size }
            return graph.constant(data.subdata(in: at..<at + size), shape: shape as [NSNumber], dataType: type)
        }
        let style = MPSGraphConvolution2DOpDescriptor(
            strideInX: 1, strideInY: 1, dilationRateInX: 1, dilationRateInY: 1, groups: 1,
            paddingStyle: .TF_SAME, dataLayout: .NCHW, weightsLayout: .OIHW)!
        input = graph.placeholder(
            shape: [1, 3, Self.side, Self.side] as [NSNumber], dataType: .float32, name: nil)
        var x = graph.cast(input, to: .float16, name: "start")
        func convolve(_ from: Int, _ to: Int) {
            let scale = take([to, 1, 1, 1])
            let steps = graph.cast(take([to, from, 3, 3], .int8), to: .float16, name: "weights")
            x = graph.convolution2D(
                x, weights: graph.multiplication(steps, scale, name: nil), descriptor: style, name: nil)
            x = graph.addition(x, take([1, to, 1, 1]), name: nil)
        }
        func bend() { x = graph.leakyReLU(with: x, alpha: 0.2, name: nil) }
        func add(_ base: MPSGraphTensor, _ share: Double) {
            x = graph.addition(
                base, graph.multiplication(x, graph.constant(share, dataType: .float16), name: nil), name: nil)
        }
        convolve(3, 64)
        let first = x
        for _ in 0..<6 {
            let block = x
            for _ in 0..<3 {
                var seen = [x]
                for i in 0..<5 {
                    x = i == 0 ? seen[0] : graph.concatTensors(seen, dimension: 1, name: nil)
                    convolve(64 + 32 * i, i < 4 ? 32 : 64)
                    if i < 4 {
                        bend()
                        seen.append(x)
                    }
                }
                add(seen[0], 0.2)
            }
            add(block, 0.2)
        }
        convolve(64, 64)
        add(first, 1)
        for scale in [2, 4] {
            x = graph.resize(
                x, size: [Self.side * scale, Self.side * scale] as [NSNumber], mode: .nearest,
                centerResult: true, alignCorners: false, layout: .NCHW, name: nil)
            convolve(64, 64)
            bend()
        }
        convolve(64, 64)
        bend()
        convolve(64, 3)
        output = graph.cast(x, to: .float32, name: "result")
    }

    private struct Chunk {
        let piece: Int
        let alpha: Bool
        let x: Int
        let y: Int
        let width: Int
        let height: Int
        let pixels: [Float]
        var column = 0
        var row = 0
    }
    private struct Content: Hashable {
        let width: Int
        let pixels: [Float]
    }

    func enlarge(_ pieces: [SkinEnhancer.Piece]) -> [SkinPixels] {
        let core = Self.side - 2 * Self.margin
        let factor = SkinEnhancer.factor
        var results = pieces.map {
            var result = SkinPixels($0.pixels.width * factor, $0.pixels.height * factor)
            for i in stride(from: 3, to: result.values.count, by: 4) { result.values[i] = 1 }
            return result
        }
        // Animations repeat most of their pixels, so each distinct chunk runs once.
        var chunks = [Content: [Chunk]]()
        for (i, piece) in pieces.enumerated() {
            let source = piece.pixels.bled()
            for alpha in source.isSolid ? [false] : [false, true] {
                for y in stride(from: 0, to: source.height, by: core) {
                    for x in stride(from: 0, to: source.width, by: core) {
                        let width = min(core, source.width - x)
                        let height = min(core, source.height - y)
                        let pixels = cut(source, alpha, x, y, width, height, wraps: piece.wraps)
                        let chunk = Chunk(
                            piece: i, alpha: alpha, x: x, y: y, width: width, height: height, pixels: pixels)
                        let area = pixels.count / 3
                        let plain = (0..<3).allSatisfy { c in
                            pixels[c * area..<(c + 1) * area].allSatisfy { $0 == pixels[c * area] }
                        }
                        if plain {
                            let color = (0..<3).map { pixels[$0 * area] }
                            put(chunk, &results) { c, _, _ in color[c] }
                        } else {
                            chunks[Content(width: width, pixels: pixels), default: []].append(chunk)
                        }
                    }
                }
            }
        }
        var tile = [[Chunk]]()
        var (column, row, shelf) = (0, 0, 0)
        func flush() {
            autoreleasepool { run(tile, &results) }
            tile = []
            (column, row, shelf) = (0, 0, 0)
        }
        for var same in chunks.values.sorted(by: {
            ($0[0].height, $0[0].width, $1[0].piece) > ($1[0].height, $1[0].width, $0[0].piece)
        }) {
            let width = same[0].width + 2 * Self.margin
            let height = same[0].height + 2 * Self.margin
            if column + width > Self.side { (column, row, shelf) = (0, row + shelf, 0) }
            if row + height > Self.side { flush() }
            (same[0].column, same[0].row) = (column, row)
            tile.append(same)
            column += width
            shelf = max(shelf, height)
        }
        if !tile.isEmpty { flush() }
        return results
    }

    private func cut(
        _ source: SkinPixels, _ alpha: Bool, _ x: Int, _ y: Int, _ width: Int, _ height: Int, wraps: Bool
    ) -> [Float] {
        let margin = Self.margin
        let (across, down) = (width + 2 * margin, height + 2 * margin)
        func at(_ i: Int, _ length: Int) -> Int {
            wraps ? (i % length + length) % length : min(length - 1, max(0, i))
        }
        return [Float](unsafeUninitializedCapacity: across * down * 3) { buffer, count in
            for row in 0..<down {
                let line = at(y + row - margin, source.height) * source.width
                for column in 0..<across {
                    let from = (line + at(x + column - margin, source.width)) * 4
                    for c in 0..<3 {
                        buffer[(c * down + row) * across + column] = source.values[from + (alpha ? 3 : c)]
                    }
                }
            }
            count = across * down * 3
        }
    }
    private func put(_ chunk: Chunk, _ results: inout [SkinPixels], _ value: (Int, Int, Int) -> Float) {
        let factor = SkinEnhancer.factor
        let width = results[chunk.piece].width
        results[chunk.piece].values.withUnsafeMutableBufferPointer { output in
            for y in 0..<chunk.height * factor {
                for x in 0..<chunk.width * factor {
                    let to = ((chunk.y * factor + y) * width + chunk.x * factor + x) * 4
                    if chunk.alpha {
                        output[to + 3] = value(0, x, y)
                    } else {
                        for c in 0..<3 { output[to + c] = value(c, x, y) }
                    }
                }
            }
        }
    }

    private func run(_ chunks: [[Chunk]], _ results: inout [SkinPixels]) {
        let (side, margin, factor) = (Self.side, Self.margin, SkinEnhancer.factor)
        var pixels = [Float](repeating: 0, count: side * side * 3)
        for chunk in chunks.map({ $0[0] }) {
            let across = chunk.width + 2 * margin
            let down = chunk.height + 2 * margin
            for c in 0..<3 {
                for y in 0..<down {
                    let from = (c * down + y) * across
                    let to = (c * side + chunk.row + y) * side + chunk.column
                    pixels.replaceSubrange(to..<to + across, with: chunk.pixels[from..<from + across])
                }
            }
        }
        let feed = MPSGraphTensorData(
            device: device, data: pixels.withUnsafeBytes { Data($0) },
            shape: [1, 3, side, side] as [NSNumber], dataType: .float32)
        let made = graph.run(
            with: queue, feeds: [input: feed], targetTensors: [output], targetOperations: nil)
        let large = side * factor
        var values = [Float](repeating: 0, count: large * large * 3)
        made[output]!.mpsndarray().readBytes(&values, strideBytes: nil)
        for same in chunks {
            let start = (same[0].row + margin) * factor * large + (same[0].column + margin) * factor
            for chunk in same {
                put(chunk, &results) { c, x, y in values[c * large * large + start + y * large + x] }
            }
        }
    }
}
