import AppKit

protocol SkinHost: NSView {
    var drawings: SkinDrawings { get }
}

final class SkinDrawings {
    struct Entry {
        let name: String
        let size: NSSize
        let state: String
        let rect: R
    }
    static weak var host: SkinHost?
    private(set) var entries: [Entry] = []
    private var base = CGAffineTransform.identity
    // A part in motion is redrawn as a whole, wherever its contents are at the moment.
    var area: R?

    func begin(in host: SkinHost, whole: Bool) {
        Self.host = host
        base = NSGraphicsContext.current?.cgContext.ctm.inverted() ?? .identity
        if whole { entries = [] }
    }
    func end() { Self.host = nil }
    func placed(_ rect: R) -> R {
        if let area { return area }
        guard let cg = NSGraphicsContext.current?.cgContext else { return rect }
        return rect.applying(cg.ctm.concatenating(base))
    }
    func add(_ name: String, _ rect: R, _ state: String) {
        let entry = Entry(name: name, size: rect.size, state: state, rect: placed(rect))
        entries.removeAll { $0.name == name && $0.rect == entry.rect }
        entries.append(entry)
    }
}

extension Surface {
    func placed(_ rect: R) -> R { drawings.placed(rect) }
}

extension NSColor {
    var hex: String {
        let c = usingColorSpace(.sRGB) ?? .black
        func part(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", part(c.redComponent), part(c.greenComponent), part(c.blueComponent))
    }
}

extension SkinTheme {
    typealias State = [String: Any]

    private static func own(_ family: String, _ id: String?) -> String? {
        id.map(SkinArt.alias).flatMap {
            SkinArt.custom.contains(family) || family == "text" || SkinArt.names[family]?.contains($0) == true
                ? family + "." + $0 : nil
        }
    }

    // Artwork for one control replaces its icon as well. Family artwork keeps the icon.
    @discardableResult
    func paint(
        _ family: String, _ id: String? = nil, in rect: R, down: Bool = false, on: Bool = false,
        hot: Bool = false, off: Bool = false, selected: Bool = false, playing: Bool = false,
        alternate: Bool = false, colors: [SkinPart] = [], change: SkinChange? = nil, ink: NSColor? = nil,
        track: Track? = nil, state: @autoclosure () -> State = [:]
    ) -> ArtMatch {
        let across = id == "hthumb" && art["scrollKey.thumbAcross"] != nil
        let own = Self.own(family, across ? "thumbAcross" : id)
        if let view = Surface.painting { view.mark(own ?? family, view.placed(rect), colors) }
        guard !art.isEmpty || artist != nil || SkinPreview.isRequested else { return .none }
        let flags = [down, on, off, selected, playing, hot, alternate]
        func scripted(_ name: String) -> ArtMatch {
            var values = state()
            for (flag, key) in zip(flags, SkinArt.states) { values[key] = flag }
            values["name"] = own ?? family
            values["id"] = id.map(SkinArt.alias) ?? ""
            if let ink { values["ink"] = ink.hex }
            if let id, family == "groove" || family == "thumb" { values["value"] = app.skinValue(id) }
            return artist!.paint(name, in: rect, state: values, track: track ?? Surface.painting?.subject)
        }
        SkinPreview.note(family, id, rect.size, state())
        for (name, match) in [(own, ArtMatch.own), (family, .family)] {
            guard let name else { continue }
            if artist?.painters.contains(name) == true { return scripted(name) }
            for (active, state) in zip(flags, SkinArt.states) where active {
                if let art = art[name + ":" + state] {
                    art.draw(in: rect, change: change, ink: ink)
                    return match
                }
            }
            if let art = art[name] {
                art.draw(in: down ? rect.offsetBy(dx: 0, dy: 0.7) : rect, change: change, ink: ink)
                return match
            }
        }
        if artist?.painters.contains("*") == true { return scripted("*") }
        if family != "text" { SkinPreview.miss(own ?? family) }
        return .none
    }

    func keepsStandard(_ art: ArtMatch, _ family: String, _ id: String? = nil) -> Bool {
        art == .none || art == .family && isScripted(family, id)
    }

    func isScripted(_ family: String, _ id: String? = nil) -> Bool {
        guard let painters = artist?.painters else { return false }
        if let own = Self.own(family, id) {
            if painters.contains(own) { return true }
            if art[own] != nil { return false }
        }
        return painters.contains(family) || (art[family] == nil && painters.contains("*"))
    }

    func hasArt(for name: String) -> Bool {
        if art[name] != nil || art[name + ":on"] != nil { return true }
        if let painters = artist?.painters, painters.contains(name) || painters.contains("*") { return true }
        guard let dot = name.firstIndex(of: "."), name.hasPrefix("window.") else { return false }
        let family = String(name[..<dot])
        return art[family] != nil || artist?.painters.contains(family) == true
    }

    static func color(_ text: String) -> NSColor? {
        if let rgb = SkinFile.color(text) { return NSColor(srgb: rgb) }
        guard let part = SkinPart.allCases.first(where: { $0.entry.name == text }) else { return nil }
        return NSColor(part.entry.reference ?? 0xffffff, part)
    }
}

func ornament(
    _ family: String, _ id: String? = nil, in rect: R, on: Bool = false, colors: [SkinPart] = [],
    state: @autoclosure () -> SkinTheme.State = [:], _ standard: () -> Void
) {
    let art = SkinTheme.current.paint(family, id, in: rect, on: on, colors: colors, state: state())
    if SkinTheme.current.keepsStandard(art, family, id) { standard() }
}

func icon(
    _ id: String, _ center: P = .zero, _ size: CGFloat = 12, down: Bool = false, on: Bool = false,
    hot: Bool = false, off: Bool = false, ink: NSColor = .keyInk, _ standard: () -> Void
) {
    let r = R(center.x - size / 2, center.y - size / 2, size, size)
    if SkinTheme.current.paint("icon", id, in: r, down: down, on: on, hot: hot, off: off, ink: ink) != .own {
        standard()
    }
}

func caption(
    _ id: String, _ text: String, in rect: R, on: Bool = false, ink: NSColor, size: CGFloat,
    center: Bool = false, _ standard: () -> Void
) {
    let state: SkinTheme.State = ["text": text, "size": Double(size), "align": center ? "center" : "left"]
    if SkinTheme.current.paint("label", id, in: rect, on: on, ink: ink, state: state) != .own { standard() }
}

extension Surface {
    func paintList(_ rect: R, _ id: String) {
        let colors: [SkinPart] = [.list, .listInk, .playing, .selection, .selectedInk]
        if SkinTheme.current.paint("list", id, in: rect, colors: colors) == .none { fill(rect, .listFace) }
    }
}
