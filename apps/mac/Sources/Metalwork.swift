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

// Built-in corners are designed around a window radius of 9.1.
func corner(_ radius: CGFloat) -> CGFloat {
    max(0, radius + (SkinTheme.current.corners ?? 9.1) - 9.1)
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
        let shell = rounded(content.insetBy(dx: 0.45, dy: 0.45), corner(8.65))
        shell.clipped { caseMetal(R(0, top, w, h - top), controlHeight: controls) }
        Hardware.casing.draw(content, radius: corner(9.1))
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
    hot: Bool = false, off: Bool = false, sunk: Bool = false, radius: CGFloat = 24,
    state: @autoclosure () -> SkinTheme.State = [:]
) -> ArtMatch {
    Hardware.key.draw(r, id, as: family, radius: radius, down: down, on: on, hot: hot, off: off, sunk: sunk, state: state())
}

func lamp(_ center: P, on: Bool) {
    Hardware.led(on).draw(R(center.x - 4.3, center.y - 4.3, 8.65, 8.65))
}

@discardableResult
func thumb(_ r: R, _ id: String, down: Bool) -> ArtMatch {
    Hardware.slider.draw(r, id, down: down)
}

func groove(_ r: R, _ id: String, fillTo: CGFloat? = nil) {
    let art = Hardware.channel.draw(r, id)
    if art == .own { return }
    let well = r.insetBy(dx: 1, dy: 1.5)
    if art == .none { rounded(well, 3.5).metal([0x121727, 0x394259, 0x9fa9bb]) }
    if let fillTo {
        let width = min(well.width, fillTo - well.minX)
        if width > 0 {
            rounded(R(well.minX, well.minY, width, well.height), 2.5).metal(
                [0x071945, 0x315694, 0x819ad0], .progress)
        }
    }
}

func grip(_ r: R) {
    guard SkinTheme.current.paint("grip", in: r, colors: [.body]) == .none else { return }
    for i in 0..<4 {
        let d = CGFloat(i) * 3.7 + 2.5
        guard d < min(r.width, r.height) - 2.5 else { break }
        let x = r.minX + d
        let y = r.minY + d
        line(x, r.maxY - 2.5, r.maxX - 2.5, y, .shine(), 1.6)
        line(x, r.maxY - 3.25, r.maxX - 3.25, y, NSColor(0x3d485e), 0.72)
    }
}

func checkMark(_ rect: R, ink: NSColor) {
    let mark = NSBezierPath()
    mark.move(to: P(x: rect.minX + 2.4, y: rect.midY))
    mark.line(to: P(x: rect.midX - 1.2, y: rect.midY + 2.65))
    mark.line(to: P(x: rect.maxX - 2.15, y: rect.midY - 2.9))
    mark.edge(ink, 1.7)
}

func triangle(_ center: P, width: CGFloat, height: CGFloat, direction: P, ink: NSColor) {
    func point(_ x: CGFloat, _ y: CGFloat) -> P {
        P(x: center.x + x * direction.x - y * direction.y, y: center.y + x * direction.y + y * direction.x)
    }
    polygon([point(-width / 2, -height / 2), point(width / 2, 0), point(-width / 2, height / 2)]).paint(ink)
}

// Nominal symbol dimensions are independent of the larger sockets and hit regions.
func transportGlyph(
    _ id: String, center: P, compact: Bool = false, active: Bool, down: Bool = false, hot: Bool = false
) {
    let ink = active ? NSColor(0x4488e0, .active) : .keyInk
    let id = id == "playPause" ? (app.isStarted ? "pause" : "play") : id
    icon(id, center, compact ? 12 : 15, down: down, on: active, hot: hot, ink: ink) {
        transportShape(id, center: center, compact: compact, active: active)
    }
}
private func transportShape(_ id: String, center: P, compact: Bool, active: Bool) {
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
        shape.append(polygon([point(-4.3, -5.8), point(6.85, 0), point(-4.3, 5.8)]))
    case "pause":
        for dx in [-3.0, 0.5] { shape.appendRect(block(dx, -5, 2.5, 10)) }
    case "stop":
        shape.appendRect(block(-4, -5, 8, 10))
    case "previous", "next":
        let direction: CGFloat = id == "previous" ? -1 : 1
        for u in [-5.4, 0.6] {
            shape.append(
                polygon([
                    point(u * direction, -4.7), point((u + 4.9) * direction, 0), point(u * direction, 4.7),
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

func speaker(_ center: P, muted: Bool, down: Bool = false, hot: Bool = false) {
    icon("mute", center, 14, down: down, on: muted, hot: hot) { speakerShape(center, muted: muted) }
}
private func speakerShape(_ center: P, muted: Bool) {
    let x = center.x
    let y = center.y
    let ink = NSColor.keyInk
    polygon([
        P(x: x - 5.4, y: y - 1.8), P(x: x - 3.1, y: y - 1.8), P(x: x - 0.65, y: y - 4.6),
        P(x: x - 0.65, y: y + 4.6), P(x: x - 3.1, y: y + 1.8), P(x: x - 5.4, y: y + 1.8),
    ]).paint(ink)
    for d in [-1.2, 1.2] {
        line(x + 1.15, y + 1.85 * d, x + 2.75, y + 3.2 * d, ink, 0.85)
    }
    line(x + 1.8, y, x + 5.0, y, ink, 0.92)
    if muted {
        line(x - 5.5, y + 5.5, x + 5.5, y - 5.5, .shine(.key), 2.75)
        line(x - 5.5, y + 5.5, x + 5.5, y - 5.5, ink, 1.5)
    }
}

func repeatGlyph(
    _ center: P, _ ink: NSColor, single: Bool, on: Bool = false, down: Bool = false, hot: Bool = false
) {
    icon(single ? "repeatOne" : "repeat", center, 16, down: down, on: on, hot: hot, ink: ink) {
        repeatShape(center, ink, single: single)
    }
}
private func repeatShape(_ center: P, _ ink: NSColor, single: Bool) {
    let x = center.x
    let y = center.y
    let loop = NSBezierPath()
    loop.move(to: P(x: x - 2.95, y: y + 2.4))
    loop.line(to: P(x: x - 4.8, y: y + 2.4))
    loop.curve(
        to: P(x: x - 6.6, y: y + 0.6), controlPoint1: P(x: x - 6, y: y + 2.4),
        controlPoint2: P(x: x - 6.6, y: y + 1.8))
    loop.line(to: P(x: x - 6.6, y: y - 1.8))
    loop.curve(
        to: P(x: x - 4.8, y: y - 3.6), controlPoint1: P(x: x - 6.6, y: y - 3.0),
        controlPoint2: P(x: x - 6, y: y - 3.6))
    loop.line(to: P(x: x + 4.8, y: y - 3.6))
    loop.curve(
        to: P(x: x + 6.6, y: y - 1.8), controlPoint1: P(x: x + 6, y: y - 3.6),
        controlPoint2: P(x: x + 6.6, y: y - 3.0))
    loop.line(to: P(x: x + 6.6, y: y + 0.6))
    loop.curve(
        to: P(x: x + 4.8, y: y + 2.4), controlPoint1: P(x: x + 6.6, y: y + 1.8),
        controlPoint2: P(x: x + 6, y: y + 2.4))
    loop.line(to: P(x: x + (single ? 2.15 : 1.2), y: y + 2.4))
    loop.edge(ink, 0.96)
    if single {
        line(x + 0.4, y - 0.35, x + 0.4, y + 1.25, ink, 1.25)
        triangle(P(x: x + 0.4, y: y - 1.2), width: 3.25, height: 6, direction: P(x: 0, y: -1), ink: ink)
    } else {
        triangle(P(x: x + 0.5, y: y + 2.4), width: 3.6, height: 6, direction: P(x: -1, y: 0), ink: ink)
    }
}

// Winamp Modern's shuffle emblem uses three staggered numbers and a curved arrow.
func shuffleGlyph(_ center: P, _ ink: NSColor, on: Bool = false, down: Bool = false, hot: Bool = false) {
    icon("shuffle", center, 16, down: down, on: on, hot: hot, ink: ink) { shuffleShape(center, ink) }
}
private func shuffleShape(_ center: P, _ ink: NSColor) {
    func p(_ x: CGFloat, _ y: CGFloat) -> P { P(x: center.x + x, y: center.y + y) }
    let digits = NSBezierPath()
    digits.move(to: p(-6.65, -2.0))
    digits.line(to: p(-5.35, -2.6))
    digits.line(to: p(-5.35, 2.35))
    digits.move(to: p(-1.8, 0.4))
    digits.curve(to: p(0.65, 2.0), controlPoint1: p(-0.8, -0.8), controlPoint2: p(1.8, 0.05))
    digits.line(to: p(-1.85, 4.4))
    digits.line(to: p(1.1, 4.4))
    digits.move(to: p(3.95, -1.3))
    digits.curve(to: p(4.75, 1.05), controlPoint1: p(7.2, -2.25), controlPoint2: p(7.3, 0.65))
    digits.curve(to: p(3.8, 3.45), controlPoint1: p(7.6, 0.9), controlPoint2: p(7.0, 4.4))
    digits.edge(ink, 0.86)
    let arrow = NSBezierPath()
    arrow.move(to: p(-3.1, -3.7))
    arrow.curve(to: p(2.35, -4.45), controlPoint1: p(-1.9, -5.35), controlPoint2: p(0.9, -5.5))
    arrow.edge(ink, 0.8)
    polygon([p(3.5, -6.05), p(3.4, -2.6), p(0.4, -3.5)]).paint(ink)
}

extension Surface {
    func windowKey(_ id: String, _ r: R) {
        let face = r.insetBy(dx: 0.55, dy: 0.7)
        let name = ["quit", "pl", "ml", "video", "cancel"].contains(id) ? "close" : id
        let art = Hardware.windowKey.draw(face, name, radius: 1.45, down: pressed == id, hot: hover == id)
        hit(id, r.insetBy(dx: -0.6, dy: -2.4))
        guard art != .own else { return }
        if art == .none {
            rounded(face.insetBy(dx: 0.6, dy: 0.6), 0.8).edge(NSColor(0x090c16), 0.82)
        }
        let x = r.midX
        let y = r.midY + (pressed == id ? 0.7 : 0)
        let ink = NSColor.windowKeyInk
        icon(name, P(x: x, y: y), 10, down: pressed == id, hot: hover == id, ink: ink) {
            windowSymbol(id, x, y, ink)
        }
    }
    private func windowSymbol(_ id: String, _ x: CGFloat, _ y: CGFloat, _ ink: NSColor) {
        switch id {
        case "system":
            for d in [-1.2, 1.2] {
                let mark = NSBezierPath()
                mark.move(to: P(x: x, y: y - 2.55 * d))
                mark.line(to: P(x: x, y: y - 1.2 * d))
                mark.line(to: P(x: x + 1.7 * d, y: y + 0.5 * d))
                mark.line(to: P(x: x + 3 * d, y: y + 0.5 * d))
                mark.edge(ink, 1.0)
            }
        case "minimize": fill(R(x - 3, y + 1, 6, 2), ink)
        case "shade":
            fill(R(x - 3, y - 1, 6, 1.5), ink)
            fill(R(x - 2, y - 3.5, 4, 1), ink)
        default:
            line(x - 2.7, y - 3.1, x + 2.7, y + 3.1, ink, 1.5)
            line(x - 2.7, y + 3.1, x + 2.7, y - 3.1, ink, 1.5)
        }
    }
}
