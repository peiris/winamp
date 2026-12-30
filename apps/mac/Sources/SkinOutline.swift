import AppKit

// The outline of an old window is made of whole pixels. This finds the line the steps stand for.
enum SkinOutline {
    private static let reach: CGFloat = 3
    private static let corner: CGFloat = 4

    static func smooth(_ path: CGPath) -> CGPath {
        let box = path.boundingBoxOfPath.integral
        guard (1...2048).contains(box.width), (1...2048).contains(box.height) else { return path }
        let (width, height) = (Int(box.width), Int(box.height))
        var cells = [UInt8](repeating: 0, count: width * height)
        cells.withUnsafeMutableBytes { bytes in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return }
            context.setShouldAntialias(false)
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.setFillColor(gray: 1, alpha: 1)
            context.addPath(path)
            context.fillPath()
        }
        func isInside(_ x: Int, _ y: Int) -> Bool {
            (0..<width).contains(x) && (0..<height).contains(y) && cells[y * width + x] > 127
        }
        let result = CGMutablePath()
        for loop in loops(width, height, isInside) {
            result.addLines(between: soften(loop).map { P(x: $0.x + box.minX, y: $0.y + box.minY) })
            result.closeSubpath()
        }
        return result
    }

    // Old slider handles are full rectangles with some of the track drawn into their corners. When a dark
    // line closes around the handle, this returns its shape without those corners.
    static func handle(_ picture: SkinPixels) -> CGPath? {
        let (width, height) = (picture.width, picture.height)
        let colors = picture.colors
        guard width > 5, height > 5, width * height < 4096 else { return nil }
        func isLine(_ i: Int) -> Bool {
            colors[i].w > 0.5 && colors[i].x * 0.3 + colors[i].y * 0.55 + colors[i].z * 0.15 < 0.42
        }
        var isOutside = [Bool](repeating: false, count: colors.count)
        var open = colors.indices.filter {
            let (x, y) = ($0 % width, $0 / width)
            return (x == 0 || y == 0 || x == width - 1 || y == height - 1) && !isLine($0)
        }
        for i in open { isOutside[i] = true }
        while let i = open.popLast() {
            let (x, y) = (i % width, i / width)
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
            where (0..<width).contains(nx) && (0..<height).contains(ny) {
                let next = ny * width + nx
                if !isOutside[next] && !isLine(next) {
                    isOutside[next] = true
                    open.append(next)
                }
            }
        }
        let drawn = colors.indices.filter { colors[$0].w > 0.5 }
        let outside = drawn.filter { isOutside[$0] }.count
        let inside = drawn.filter { !isOutside[$0] && !isLine($0) }.count
        guard outside > 0, outside * 20 < drawn.count * 7, inside * 5 > drawn.count * 2 else { return nil }
        let path = CGMutablePath()
        for loop in loops(width, height, { x, y in
            (0..<width).contains(x) && (0..<height).contains(y) && !isOutside[y * width + x]
        }) {
            path.addLines(between: soften(loop).map { P(x: $0.x, y: CGFloat(height) - $0.y) })
            path.closeSubpath()
        }
        return path
    }

    private struct Step: Hashable {
        let x: Int
        let y: Int
        let dx: Int
        let dy: Int
    }

    // Walks around each shape with the shape on the right and returns the corners.
    private static func loops(_ width: Int, _ height: Int, _ isInside: (Int, Int) -> Bool) -> [[P]] {
        var steps = Set<Step>()
        for y in 0..<height {
            for x in 0..<width where isInside(x, y) {
                if !isInside(x, y - 1) { steps.insert(Step(x: x, y: y, dx: 1, dy: 0)) }
                if !isInside(x + 1, y) { steps.insert(Step(x: x + 1, y: y, dx: 0, dy: 1)) }
                if !isInside(x, y + 1) { steps.insert(Step(x: x + 1, y: y + 1, dx: -1, dy: 0)) }
                if !isInside(x - 1, y) { steps.insert(Step(x: x, y: y + 1, dx: 0, dy: -1)) }
            }
        }
        var result = [[P]]()
        while let first = steps.first {
            var corners = [P]()
            var step = first
            repeat {
                steps.remove(step)
                let (x, y) = (step.x + step.dx, step.y + step.dy)
                let turns = [(-step.dy, step.dx), (step.dx, step.dy), (step.dy, -step.dx)]
                let next = turns.lazy.map { Step(x: x, y: y, dx: $0.0, dy: $0.1) }.first {
                    $0 == first || steps.contains($0)
                }
                guard let next else { break }
                if (next.dx, next.dy) != (step.dx, step.dy) { corners.append(P(x: x, y: y)) }
                step = next
            } while step != first
            if corners.count > 3 { result.append(corners) }
        }
        return result
    }

    private static func soften(_ corners: [P]) -> [P] {
        let count = corners.count
        return corners.indices.flatMap { i -> [P] in
            let (before, at, after) = (corners[(i + count - 1) % count], corners[i], corners[(i + 1) % count])
            let lengths = [before, after].map { abs($0.x - at.x) + abs($0.y - at.y) }
            guard lengths.min()! < corner else { return [at] }
            return zip([before, after], lengths).map { end, length in
                let share = min(length / 2, reach) / length
                return P(x: at.x + (end.x - at.x) * share, y: at.y + (end.y - at.y) * share)
            }
        }
    }
}
