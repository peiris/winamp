import AppKit
import CoreText

enum SkinFontRole: String, CaseIterable {
    case text, list, menu, buttons, title, clock, display
}

// Letters cut from one picture, the way classic skins store them.
final class SkinGlyphs {
    let cell: NSSize
    let height: CGFloat?
    private let spacing: CGFloat
    private let widths: [Character: CGFloat]
    private let tint: Bool
    private let sheet: CGImage
    private var cells = [Character: R]()
    private var glyphs = [String: CGImage]()

    init(
        _ data: Data, rows: [String], cell: NSSize, spacing: CGFloat, widths: [Character: CGFloat],
        height: CGFloat?, tint: Bool
    ) throws {
        guard let sheet = SkinBuilder.decode(data) else {
            throw SkinError("is not a readable image or has too many pixels")
        }
        self.sheet = sheet
        self.cell = cell
        self.spacing = spacing
        self.widths = widths
        self.height = height
        self.tint = tint
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() where cells[c] == nil {
                cells[c] = R(CGFloat(x) * cell.width, CGFloat(y) * cell.height, cell.width, cell.height)
            }
        }
    }
    private func find(_ c: Character) -> Character? {
        [String(c), c.uppercased(), c.lowercased()].compactMap(\.first).first { cells[$0] != nil }
    }
    private func advance(_ c: Character) -> CGFloat { (widths[c] ?? cell.width) + spacing }
    func width(_ text: String) -> CGFloat { max(0, text.reduce(0) { $0 + advance($1) } - spacing) }

    private func glyph(_ c: Character, _ ink: NSColor, _ size: NSSize) -> CGImage? {
        guard let c = find(c), let rect = cells[c] else { return nil }
        let key = String(c) + "\(size)" + (tint ? "\(ink)" : "")
        if let glyph = glyphs[key] { return glyph }
        guard var glyph = sheet.cropping(to: rect)?.shrunk(to: size) else { return nil }
        if tint,
            let context = CGContext(
                data: nil, width: glyph.width, height: glyph.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        {
            let area = R(0, 0, CGFloat(glyph.width), CGFloat(glyph.height))
            context.draw(glyph, in: area)
            context.setBlendMode(.sourceIn)
            context.setFillColor(ink.cgColor)
            context.fill(area)
            glyph = context.makeImage() ?? glyph
        }
        if glyphs.count > 600 { glyphs = [:] }
        glyphs[key] = glyph
        return glyph
    }
    func draw(_ text: String, at p: P, scale: CGFloat, ink: NSColor) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        let zoom = scale * hypot(cg.deviceMatrix.a, cg.deviceMatrix.b)
        let size = NSSize(width: cell.width * zoom, height: cell.height * zoom)
        cg.interpolationQuality = .none
        let start = cg.snapped(R(p.x, p.y, cell.width * scale, cell.height * scale)).origin
        cg.translateBy(x: start.x, y: start.y)
        cg.scaleBy(x: scale, y: -scale)
        var x: CGFloat = 0
        for c in text {
            if let glyph = glyph(c, ink, size) {
                cg.draw(glyph, in: cg.snapped(R(x, -cell.height, cell.width, cell.height)))
            }
            x += advance(c)
        }
        cg.restoreGState()
    }
}

enum SkinFont {
    case letters(NSFont, CGFloat)
    case glyphs(SkinGlyphs)

    static func letters(_ data: Data, scale: CGFloat) throws -> SkinFont {
        guard let list = CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor],
            let first = list.first
        else { throw SkinError("is not a readable font") }
        return .letters(CTFontCreateWithFontDescriptor(first, 10, nil) as NSFont, scale)
    }
    func sized(_ size: CGFloat) -> NSFont? {
        guard case .letters(let font, let scale) = self else { return nil }
        // AppKit sometimes returns nothing here for a font that came from data.
        let sized: NSFont? = font.withSize(size * scale)
        return sized ?? CTFontCreateWithFontDescriptor(font.fontDescriptor, size * scale, nil) as NSFont
    }
}

extension SkinTheme {
    func face(_ role: SkinFontRole) -> SkinFont? {
        guard !fonts.isEmpty else { return nil }
        return fonts[role.rawValue]
            ?? ([.list, .menu, .buttons].contains(role) ? fonts[SkinFontRole.text.rawValue] : nil)
    }
    func font(_ role: SkinFontRole, _ size: CGFloat) -> NSFont? { face(role)?.sized(size) }
    // A wide typeface shrinks to stay inside a control made for the standard one.
    func fitted(_ text: String, _ role: SkinFontRole, _ size: CGFloat, _ room: CGFloat) -> NSFont? {
        guard let font = font(role, size) else { return nil }
        let width = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 1
        return width > room ? self.font(role, max(4, size * room / width)) : font
    }
}
func skinFont(_ role: SkinFontRole, _ name: String, _ size: CGFloat) -> NSFont {
    SkinTheme.current.font(role, size) ?? NSFont(name: name, size: size) ?? .systemFont(ofSize: size)
}

// One line in a skin's own typeface, measured once.
struct SkinLine {
    let text: String
    let font: SkinFont
    let width: CGFloat
    private let size: CGFloat
    private let scale: CGFloat

    init(_ text: String, font: SkinFont, size: CGFloat, height: CGFloat) {
        self.text = text
        self.font = font
        switch font {
        case .glyphs(let glyphs):
            scale = (glyphs.height ?? height) / glyphs.cell.height
            self.size = glyphs.cell.height * scale
            width = glyphs.width(text) * scale
        case .letters:
            scale = 1
            self.size = size
            width = ceil((text as NSString).size(withAttributes: [.font: font.sized(size)!]).width)
        }
    }
    func draw(x: CGFloat, midY: CGFloat, ink: NSColor) {
        SkinPreview.read(text, R(x, midY - size / 2, width, size), ink)
        switch font {
        case .glyphs(let glyphs): glyphs.draw(text, at: P(x: x, y: midY - size / 2), scale: scale, ink: ink)
        case .letters:
            let line = NSAttributedString(
                string: text, attributes: [.font: font.sized(size)!, .foregroundColor: ink])
            line.draw(at: P(x: x, y: midY - line.size().height / 2))
        }
    }
}
