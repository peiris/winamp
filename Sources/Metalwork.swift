import AppKit

// All geometry is in logical skin coordinates. AppKit applies the window and display scales.
func rounded(_ r: R, _ radius: CGFloat) -> NSBezierPath {
    let radius = min(radius, r.width / 2, r.height / 2)
    return NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
}

func polygon(_ points: [P]) -> NSBezierPath {
    let path = NSBezierPath()
    guard let first = points.first else { return path }
    path.move(to: first)
    for point in points.dropFirst() { path.line(to: point) }
    path.close()
    return path
}

func line(_ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ color: NSColor, _ width: CGFloat = 1) {
    let path = NSBezierPath()
    path.move(to: P(x: x, y: y))
    path.line(to: P(x: x2, y: y2))
    path.edge(color, width)
}

private var ramps: [[Int]: NSGradient] = [:]
private func ramp(_ colors: [Int], _ part: SkinPart) -> NSGradient {
    let stops = colors.map { SkinTheme.current.rgb($0, part) }
    if let cached = ramps[stops] { return cached }
    let gradient = NSGradient(colors: stops.map { NSColor(srgb: $0) })!
    ramps[stops] = gradient
    return gradient
}

// Built-in corners are designed around a window radius of 7.6.
func corner(_ radius: CGFloat) -> CGFloat {
    max(0, radius + (SkinTheme.current.corners ?? 7.6) - 7.6)
}

// A single vertical reflection runs through the frame, dividers and controls.
// Stretch the upper face on resize, keeping the bottom roll aligned with the keys.
func caseMetal(_ rect: R, controlHeight: CGFloat, transport: Bool = false) {
    guard rect.height > 0 else { return }
    let roll = min(controlHeight / rect.height, 0.55)
    let face = 1 - roll
    let body = [0xe6eaf2, 0xcbd2df, 0xbac2d1, 0xb1baca, 0x9ca7ba, 0x919cb1]
    let lower =
        transport
        ? [0xa3adbf, 0xb6bdcd, 0x9da6b8, 0x7d879a, 0x636e82, 0x566075, 0x738095, 0xa2aabb]
        : [0x9ca8bc, 0xb1bbce, 0xc8d1e1, 0xe0e5ef, 0xd6ddea, 0xc3ccdc, 0xafb9cc, 0x949eb2]
    let colors = (body + lower).map { NSColor($0) }
    let stops: [CGFloat] =
        [0, face * 0.14, face * 0.37, face * 0.65, face * 0.87, face]
        + (1...lower.count).map { face + roll * CGFloat($0) / CGFloat(lower.count) }
    NSGradient(colors: colors, atLocations: stops, colorSpace: .sRGB)?.draw(in: rect, angle: 90)
}

extension Surface {
    func paintCase(_ id: String, below top: CGFloat, controls: CGFloat) {
        guard SkinTheme.current.paint("window", id, in: content, colors: [.body]) == .none else { return }
        let shell = rounded(content.insetBy(dx: 0.45, dy: 0.45), corner(7.2))
        shell.clipped { caseMetal(R(0, top, w, h - top), controlHeight: controls) }
        Hardware.casing.draw(content, radius: corner(7.6))
        shell.edge(NSColor(0x161e2e), 0.9)
    }
}

extension NSBezierPath {
    func paint(_ color: NSColor) {
        color.setFill()
        fill()
    }
    func edge(_ color: NSColor, _ width: CGFloat = 1) {
        lineWidth = width
        lineJoinStyle = .round
        lineCapStyle = .round
        color.setStroke()
        stroke()
    }
    func metal(_ colors: [Int], _ part: SkinPart = .body, angle: CGFloat = 90) {
        ramp(colors, part).draw(in: self, angle: angle)
    }
    func clipped(_ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        addClip()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }
}

func recess(_ r: R, radius: CGFloat) {
    Hardware.socket.draw(r, radius: radius)
}

@discardableResult
func metalKey(
    _ r: R, _ id: String? = nil, as family: String? = nil, down: Bool = false, on: Bool = false,
    hot: Bool = false, radius: CGFloat = 20
) -> ArtMatch {
    Hardware.key.draw(r, id, as: family, radius: radius, down: down, on: on, hot: hot)
}

func lamp(_ center: P, on: Bool) {
    Hardware.led(on).draw(R(center.x - 3.6, center.y - 3.6, 7.2, 7.2))
}

@discardableResult
func thumb(_ r: R, _ id: String, down: Bool) -> ArtMatch {
    Hardware.slider.draw(r, id, down: down)
}

func groove(_ r: R, _ id: String, fillTo: CGFloat? = nil) {
    let art = Hardware.channel.draw(r, id)
    if art == .own { return }
    let well = r.insetBy(dx: 1, dy: 1.25)
    if art == .none { rounded(well, 3).metal([0x121727, 0x394259, 0x9fa9bb]) }
    if let fillTo {
        let width = min(well.width, fillTo - well.minX)
        if width > 0 {
            rounded(R(well.minX, well.minY, width, well.height), 2).metal(
                [0x071945, 0x315694, 0x819ad0], .progress)
        }
    }
}

func grip(_ r: R) {
    for i in 0..<4 {
        let d = CGFloat(i) * 3.1 + 2
        guard d < min(r.width, r.height) - 2 else { break }
        let x = r.minX + d
        let y = r.minY + d
        line(x, r.maxY - 2, r.maxX - 2, y, .shine(), 1.35)
        line(x, r.maxY - 2.7, r.maxX - 2.7, y, NSColor(0x3d485e), 0.72)
    }
}

func checkMark(_ rect: R, ink: NSColor) {
    let mark = NSBezierPath()
    mark.move(to: P(x: rect.minX + 2, y: rect.midY))
    mark.line(to: P(x: rect.midX - 1, y: rect.midY + 2.2))
    mark.line(to: P(x: rect.maxX - 1.8, y: rect.midY - 2.4))
    mark.edge(ink, 1.4)
}

func triangle(_ center: P, width: CGFloat, height: CGFloat, direction: P, ink: NSColor) {
    func point(_ x: CGFloat, _ y: CGFloat) -> P {
        P(x: center.x + x * direction.x - y * direction.y, y: center.y + x * direction.y + y * direction.x)
    }
    polygon([point(-width / 2, -height / 2), point(width / 2, 0), point(-width / 2, height / 2)]).paint(ink)
}

// Nominal symbol dimensions are independent of the larger sockets and hit regions.
func transportGlyph(_ id: String, center: P, compact: Bool = false, active: Bool) {
    let x = center.x
    let y = center.y
    let scale: CGFloat = compact ? 0.78 : 1
    func point(_ u: CGFloat, _ v: CGFloat) -> P { P(x: x + u * scale, y: y + v * scale) }
    func block(_ u: CGFloat, _ v: CGFloat, _ w: CGFloat, _ h: CGFloat) -> R {
        R(origin: point(u, v), size: NSSize(width: w * scale, height: h * scale))
    }
    let shape = NSBezierPath()
    switch id {
    case "play":
        shape.append(polygon([point(-3.6, -4.85), point(5.7, 0), point(-3.6, 4.85)]))
    case "pause":
        for dx in [-2.5, 0.5] { shape.appendRect(block(dx, -4, 2, 8)) }
    case "stop":
        shape.appendRect(block(-3.5, -4, 7, 8))
    case "previous", "next":
        let direction: CGFloat = id == "previous" ? -1 : 1
        for u in [-4.5, 0.5] {
            shape.append(
                polygon([
                    point(u * direction, -3.9), point((u + 4.1) * direction, 0), point(u * direction, 3.9),
                ]))
        }
    default: return
    }
    if active {
        shape.metal([0x78b8ff, 0x4488e0, 0x2356ad, 0x4c7dc7], .active)
        shape.edge(NSColor(0x143879, .active), 0.75 * scale)
    } else {
        shape.paint(NSColor.keyInk)
    }
}

func speaker(_ center: P, muted: Bool) {
    let x = center.x
    let y = center.y
    let ink = NSColor.keyInk
    polygon([
        P(x: x - 4.5, y: y - 1.5), P(x: x - 2.6, y: y - 1.5), P(x: x - 0.55, y: y - 3.85),
        P(x: x - 0.55, y: y + 3.85), P(x: x - 2.6, y: y + 1.5), P(x: x - 4.5, y: y + 1.5),
    ]).paint(ink)
    for d in [-1.0, 1.0] {
        line(x + 0.95, y + 1.85 * d, x + 2.3, y + 3.2 * d, ink, 0.85)
    }
    line(x + 1.5, y, x + 4.15, y, ink, 0.92)
    if muted {
        line(x - 4.6, y + 4.6, x + 4.6, y - 4.6, .shine(.key), 2.3)
        line(x - 4.6, y + 4.6, x + 4.6, y - 4.6, ink, 1.25)
    }
}

func repeatGlyph(_ center: P, _ ink: NSColor, single: Bool) {
    let x = center.x
    let y = center.y
    let loop = NSBezierPath()
    loop.move(to: P(x: x - 2.45, y: y + 2))
    loop.line(to: P(x: x - 4, y: y + 2))
    loop.curve(
        to: P(x: x - 5.5, y: y + 0.5), controlPoint1: P(x: x - 5, y: y + 2),
        controlPoint2: P(x: x - 5.5, y: y + 1.5))
    loop.line(to: P(x: x - 5.5, y: y - 1.5))
    loop.curve(
        to: P(x: x - 4, y: y - 3), controlPoint1: P(x: x - 5.5, y: y - 2.5),
        controlPoint2: P(x: x - 5, y: y - 3))
    loop.line(to: P(x: x + 4, y: y - 3))
    loop.curve(
        to: P(x: x + 5.5, y: y - 1.5), controlPoint1: P(x: x + 5, y: y - 3),
        controlPoint2: P(x: x + 5.5, y: y - 2.5))
    loop.line(to: P(x: x + 5.5, y: y + 0.5))
    loop.curve(
        to: P(x: x + 4, y: y + 2), controlPoint1: P(x: x + 5.5, y: y + 1.5),
        controlPoint2: P(x: x + 5, y: y + 2))
    loop.line(to: P(x: x + (single ? 1.8 : 1), y: y + 2))
    loop.edge(ink, 0.96)
    if single {
        line(x + 0.35, y - 0.3, x + 0.35, y + 1.05, ink, 1.05)
        triangle(P(x: x + 0.35, y: y - 1), width: 2.7, height: 5, direction: P(x: 0, y: -1), ink: ink)
    } else {
        triangle(P(x: x + 0.4, y: y + 2), width: 3.0, height: 5, direction: P(x: -1, y: 0), ink: ink)
    }
}

// Winamp Modern's shuffle emblem uses three staggered numbers and a curved arrow.
func shuffleGlyph(_ center: P, _ ink: NSColor) {
    func p(_ x: CGFloat, _ y: CGFloat) -> P { P(x: center.x + x, y: center.y + y) }
    let digits = NSBezierPath()
    digits.move(to: p(-5.55, -1.65))
    digits.line(to: p(-4.45, -2.15))
    digits.line(to: p(-4.45, 1.95))
    digits.move(to: p(-1.5, 0.35))
    digits.curve(to: p(0.55, 1.65), controlPoint1: p(-0.65, -0.65), controlPoint2: p(1.5, 0.05))
    digits.line(to: p(-1.55, 3.65))
    digits.line(to: p(0.9, 3.65))
    digits.move(to: p(3.3, -1.08))
    digits.curve(to: p(3.95, 0.86), controlPoint1: p(6, -1.88), controlPoint2: p(6.1, 0.55))
    digits.curve(to: p(3.15, 2.89), controlPoint1: p(6.35, 0.75), controlPoint2: p(5.85, 3.65))
    digits.edge(ink, 0.86)
    let arrow = NSBezierPath()
    arrow.move(to: p(-2.6, -3.1))
    arrow.curve(to: p(1.95, -3.72), controlPoint1: p(-1.6, -4.47), controlPoint2: p(0.75, -4.6))
    arrow.edge(ink, 0.8)
    polygon([p(2.92, -5.05), p(2.83, -2.18), p(0.35, -2.91)]).paint(ink)
}

extension Surface {
    func windowKey(_ id: String, _ r: R) {
        let face = r.insetBy(dx: 0.45, dy: 0.6)
        let name = ["quit", "pl", "ml", "video", "cancel"].contains(id) ? "close" : id
        let art = Hardware.windowKey.draw(face, name, radius: 1.2, down: pressed == id, hot: hover == id)
        hit(id, r.insetBy(dx: -0.5, dy: -2))
        guard art != .own else { return }
        if art == .none {
            rounded(face.insetBy(dx: 0.48, dy: 0.48), 0.65).edge(NSColor(0x090c16), 0.82)
        }
        let x = r.midX
        let y = r.midY + (pressed == id ? 0.6 : 0)
        let ink = NSColor.windowKeyInk
        switch id {
        case "system":
            for d in [-1.0, 1.0] {
                let mark = NSBezierPath()
                mark.move(to: P(x: x, y: y - 2.55 * d))
                mark.line(to: P(x: x, y: y - 1.2 * d))
                mark.line(to: P(x: x + 1.7 * d, y: y + 0.5 * d))
                mark.line(to: P(x: x + 3 * d, y: y + 0.5 * d))
                mark.edge(ink, 1.0)
            }
        case "minimize": fill(R(x - 2.5, y + 1, 5, 1.65), ink)
        case "shade":
            fill(R(x - 2.5, y - 1, 5, 1.1), ink)
            fill(R(x - 1.5, y - 3, 3, 1), ink)
        default:
            line(x - 2.25, y - 2.6, x + 2.25, y + 2.6, ink, 1.25)
            line(x - 2.25, y + 2.6, x + 2.25, y - 2.6, ink, 1.25)
        }
    }
}
