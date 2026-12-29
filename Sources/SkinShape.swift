import CoreGraphics

enum SkinShape {
    private static var cache = [String: CGPath]()

    static func path(_ text: String) -> CGPath? {
        if let path = cache[text] { return path }
        guard text.utf8.count <= 60_000 else { return nil }
        var reader = Reader(text: Array(text.utf8))
        let path = reader.path()
        if cache.count > 500 { cache = [:] }
        cache[text] = path
        return path
    }

    private struct Reader {
        let text: [UInt8]
        var at = 0

        private mutating func skip() {
            while at < text.count, [32, 9, 10, 13, 44].contains(text[at]) { at += 1 }
        }
        private mutating func number() -> CGFloat? {
            skip()
            let start = at
            func digits() { while at < text.count, (48...57).contains(text[at]) { at += 1 } }
            if at < text.count, text[at] == 43 || text[at] == 45 { at += 1 }
            digits()
            if at < text.count, text[at] == 46 {
                at += 1
                digits()
            }
            if at + 1 < text.count, text[at] | 32 == 101 {
                let mark = at
                at += 1
                if text[at] == 43 || text[at] == 45 { at += 1 }
                let first = at
                digits()
                if at == first { at = mark }
            }
            guard let value = Double(String(decoding: text[start..<at], as: UTF8.self)), value.isFinite else {
                at = start
                return nil
            }
            return value
        }
        // The flags of an arc may be written without a space after them.
        private mutating func flag() -> Bool? {
            skip()
            guard at < text.count, text[at] == 48 || text[at] == 49 else { return nil }
            at += 1
            return text[at - 1] == 49
        }

        mutating func path() -> CGPath {
            let path = CGMutablePath()
            var here = CGPoint.zero, start = CGPoint.zero
            var bend: CGPoint?, curve: CGPoint?
            var command: UInt8 = 0
            while true {
                skip()
                guard at < text.count else { break }
                let c = text[at]
                if (65...90).contains(c) || (97...122).contains(c) {
                    command = c
                    at += 1
                } else if command == 0 {
                    break
                }
                let relative = command >= 97
                func place(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                    relative ? CGPoint(x: here.x + x, y: here.y + y) : CGPoint(x: x, y: y)
                }
                func point() -> CGPoint? {
                    guard let x = number(), let y = number() else { return nil }
                    return place(x, y)
                }
                func mirrored(_ old: CGPoint?) -> CGPoint {
                    old.map { CGPoint(x: 2 * here.x - $0.x, y: 2 * here.y - $0.y) } ?? here
                }
                let kind = command & 0xdf
                if path.isEmpty, [65, 67, 72, 76, 81, 83, 84, 86].contains(kind) { path.move(to: here) }
                switch kind {
                case 77:
                    guard let p = point() else { return path }
                    path.move(to: p)
                    (here, start) = (p, p)
                    command = relative ? 108 : 76
                    (bend, curve) = (nil, nil)
                case 76, 72, 86:
                    var next: CGPoint?
                    if kind == 76 {
                        next = point()
                    } else if let value = number() {
                        next =
                            kind == 72
                            ? CGPoint(x: relative ? here.x + value : value, y: here.y)
                            : CGPoint(x: here.x, y: relative ? here.y + value : value)
                    }
                    guard let next else { return path }
                    path.addLine(to: next)
                    here = next
                    (bend, curve) = (nil, nil)
                case 67, 83:
                    let first = kind == 67 ? point() : mirrored(curve)
                    guard let first, let second = point(), let end = point() else { return path }
                    path.addCurve(to: end, control1: first, control2: second)
                    here = end
                    (bend, curve) = (nil, second)
                case 81, 84:
                    let control = kind == 81 ? point() : mirrored(bend)
                    guard let control, let end = point() else { return path }
                    path.addQuadCurve(to: end, control: control)
                    here = end
                    (bend, curve) = (control, nil)
                case 65:
                    guard let rx = number(), let ry = number(), let turn = number(), let large = flag(),
                        let sweep = flag(), let end = point()
                    else { return path }
                    arc(path, from: here, to: end, abs(rx), abs(ry), turn * .pi / 180, large, sweep)
                    here = end
                    (bend, curve) = (nil, nil)
                case 90:
                    if !path.isEmpty { path.closeSubpath() }
                    here = start
                    (bend, curve) = (nil, nil)
                    command = 0
                default: return path
                }
            }
            return path
        }

        private func arc(
            _ path: CGMutablePath, from a: CGPoint, to b: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ turn: CGFloat,
            _ large: Bool, _ sweep: Bool
        ) {
            guard rx > 0, ry > 0, a != b else {
                path.addLine(to: b)
                return
            }
            let (c, s) = (cos(turn), sin(turn))
            let half = CGPoint(x: (a.x - b.x) / 2, y: (a.y - b.y) / 2)
            let x = (c * half.x + s * half.y) / rx, y = (c * half.y - s * half.x) / ry
            let span = x * x + y * y
            let grow = max(1, span.squareRoot())
            let share = max(0, 1 / min(1, span) - 1).squareRoot() * (large == sweep ? -1 : 1)
            let middle = span > 1 ? CGPoint.zero : CGPoint(x: share * y, y: -share * x)
            let first = atan2(y / grow - middle.y, x / grow - middle.x)
            let last = atan2(-y / grow - middle.y, -x / grow - middle.x)
            let (wide, tall) = (rx * grow, ry * grow)
            let center = CGPoint(
                x: c * middle.x * wide - s * middle.y * tall + (a.x + b.x) / 2,
                y: s * middle.x * wide + c * middle.y * tall + (a.y + b.y) / 2)
            var delta = last - first
            if sweep, delta < 0 { delta += 2 * .pi }
            if !sweep, delta > 0 { delta -= 2 * .pi }
            let place = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: turn).scaledBy(x: wide, y: tall)
            path.addRelativeArc(center: .zero, radius: 1, startAngle: first, delta: delta, transform: place)
        }
    }
}
