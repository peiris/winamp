import AppKit

// Group names match the Winamp Modern color presets bundled under the MIT license.
enum SkinPart: String, CaseIterable {
    case body = "Backgrounds"
    case shelf = "Backgrounds2"
    case bolt = "Bolt"
    case title = "Titlebar"
    case titleInk = "TitlebarText"
    case trim = "TitlebarElements"
    case menu = "Menubar"
    case menuInk = "MenubarText"
    case key = "Buttons"
    case hover = "ButtonsHover"
    case keyInk = "ButtonText"
    case active = "ButtonsActive"
    case glow = "ButtonGlow"
    case scroll = "Scrollbar Buttons"
    case led = "Led"
    case progress = "ProgressBar"
    case display = "Display"
    case digits = "DisplayElements"
    case spectrum = "DisplayVis"
    case ticker = "DisplaySongtickerBG"
    case tickerInk = "DisplaySongticker"
    case shadeInk = "DisplaySongtickerShade"
    case text = "TextDark"
    case scale = "BGOverlayBright"
    case config = "BG2Textoverlay"
    case list = "ListBackground"
    case listInk = "ListText"
    case playing = "ListTextCurrent"
    case selection = "ListSelBackground"
    case selectedInk = "ListTextSelected"
}

// Each group specifies three gain adjustments in 1/4096 units, a grayscale
// mode and a highlight boost. Apply them to colors, including lit mesh vertices.
// Installed skins map brightness to a ramp through the color they name.
struct Tone {
    private let gain: SIMD3<Double>
    private let gray: Int
    private let boost: Bool
    private var ramp: [(light: Double, color: SIMD3<Double>)] = []
    init(_ values: [Int]) {
        gain = 1 + SIMD3(Double(values[0]), Double(values[1]), Double(values[2])) / 4096
        gray = values[3]
        boost = values[4] != 0
    }
    init(_ color: Int, reference: Int?, shadow: Int?, highlight: Int?) {
        self.init([0, 0, 0, 0, 0])
        let middle = Self.channels(color)
        guard let reference else {
            ramp = [(0, middle)]
            return
        }
        let light = Self.light(Self.channels(reference))
        let white = SIMD3<Double>(repeating: 255)
        let bright = (middle * (255 / light)).clamped(lowerBound: .zero, upperBound: white)
        ramp = [
            (0, shadow.map(Self.channels) ?? .zero), (light, middle),
            (255, highlight.map(Self.channels) ?? bright + (white - bright) * 0.18),
        ]
    }
    private static func channels(_ color: Int) -> SIMD3<Double> {
        SIMD3(Double(color >> 16), Double((color >> 8) & 255), Double(color & 255))
    }
    private static func light(_ color: SIMD3<Double>) -> Double {
        (54 * color.x + 183 * color.y + 19 * color.z) / 256
    }
    func apply(_ color: SIMD3<Double>) -> SIMD3<Double> {
        var channels = color.clamped(lowerBound: .zero, upperBound: SIMD3(repeating: 255))
        if ramp.count == 1 { return ramp[0].color }
        if !ramp.isEmpty {
            let light = Self.light(channels)
            let low = light < ramp[1].light ? 0 : 1
            let part = (light - ramp[low].light) / (ramp[low + 1].light - ramp[low].light)
            return ramp[low].color + (ramp[low + 1].color - ramp[low].color) * part
        }
        if gray == 1 { channels = SIMD3(repeating: channels.max()) }
        if gray == 2 { channels = SIMD3(repeating: channels.sum() / 3) }
        if boost { channels = 127.5 + channels / 2 }
        return (channels * gain).clamped(lowerBound: .zero, upperBound: SIMD3(repeating: 255))
    }
    func rgb(_ color: Int) -> Int {
        let c = apply(Self.channels(color))
        return (Int(c.x) << 16) | (Int(c.y) << 8) | Int(c.z)
    }
}

struct SkinContent {
    var meter = [Int]()
    var corners: CGFloat?
    var onePlayButton = false
    var layouts = [SkinWindow: SkinLayout]()
    var margins = [SkinWindow: NSEdgeInsets]()
    var art = [String: SkinArt]()
    var fonts = [String: SkinFont]()
    var sounds = [String: NSSound]()
    var script: String?
    var rows = [SkinRow.Kind: SkinLayout]()
    var heights = [SkinRow.Kind: CGFloat]()
    var menu = SkinMenuStyle()
    var visualizers: [SkinVisualizer] = []
}

// Resolve each material before drawing. The glass has stronger color than
// the brushed case, and the mesh renderer still computes its own reflections.
final class SkinTheme {
    let id = UUID()
    static let builtIn =
        [
            SkinTheme("Winamp Modern"),
            SkinTheme(
                "Graphite",
                glass: [0x000000, 0x101319, 0x292d35, 0x626b7b, 0xabb5c2, 0xffffff],
                metal: [0x000000, 0x15171a, 0x35393f, 0x696e76, 0xb4b9c0, 0xffffff]),
            SkinTheme(
                "Ocean",
                glass: [0x000000, 0x021e2b, 0x00435b, 0x00829a, 0x72d4df, 0xffffff],
                metal: [0x000000, 0x0d1c24, 0x274351, 0x5c8290, 0xaac8d0, 0xffffff]),
            SkinTheme(
                "Copper",
                glass: [0x000000, 0x301206, 0x6c2f10, 0xac5626, 0xffae68, 0xffffff],
                metal: [0x000000, 0x25170f, 0x553a2d, 0x996d55, 0xdeb898, 0xffffff]),
            SkinTheme(
                "Moss",
                glass: [0x000000, 0x0d210d, 0x234a21, 0x51843a, 0xa6d779, 0xffffff],
                metal: [0x000000, 0x141e14, 0x364932, 0x6a835e, 0xbac9aa, 0xffffff]),
            SkinTheme(
                "Violet",
                glass: [0x000000, 0x1e103d, 0x472775, 0x8253b5, 0xc79afa, 0xffffff],
                metal: [0x000000, 0x1b1726, 0x443957, 0x80729a, 0xc6bbdc, 0xffffff]),
        ] + modernPresets()
    static var installed: [SkinTheme] = [] {
        didSet {
            all = builtIn + installed
            order = sorted()
            Hardware.reset()
        }
    }
    private(set) static var all = builtIn
    private(set) static var order = sorted()
    // Keep persisted theme numbers stable when the visible list is sorted.
    private static func sorted() -> [Int] {
        [0]
            + all.indices.dropFirst().sorted {
                let left = all[$0]
                let right = all[$1]
                if left.isInstalled != right.isInstalled { return left.isInstalled }
                if left.isPreset != right.isPreset { return left.isPreset }
                return left.name.localizedStandardCompare(right.name) == .orderedAscending
            }
    }

    private static func modernPresets() -> [SkinTheme] {
        struct Preset: Decodable {
            let name: String
            let groups: [String: [Int]]
        }
        guard let url = Bundle.main.url(forResource: "ColorThemes", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let presets = try? JSONDecoder().decode([Preset].self, from: data)
        else { return [] }
        return presets.map { preset in
            var groups = [SkinPart: Tone]()
            for (name, values) in preset.groups {
                if let part = SkinPart(rawValue: name), values.count == 5 {
                    groups[part] = Tone(values)
                }
            }
            return SkinTheme(preset.name, groups: groups)
        }
    }

    static var current = builtIn[0]
    let name: String
    private let glass, metal: [Int]
    private let groups: [SkinPart: Tone]
    var isPreset: Bool { !groups.isEmpty }
    var folder: URL?
    // The list of skins only needs names. Pictures, sounds and scripts are read for the skin in use.
    let isLoaded: Bool
    let art: [String: SkinArt]
    let meter: [Int]
    let corners: CGFloat?
    let onePlayButton: Bool
    let layouts: [SkinWindow: SkinLayout]
    let margins: [SkinWindow: NSEdgeInsets]
    let fonts: [String: SkinFont]
    let sounds: [String: NSSound]
    let script: String?
    let rows: [SkinRow.Kind: SkinLayout]
    let heights: [SkinRow.Kind: CGFloat]
    let menu: SkinMenuStyle
    let visualizers: [SkinVisualizer]
    weak var artist: SkinScript?
    var isInstalled: Bool { folder != nil }
    private(set) lazy var showsLyrics =
        layouts.values.contains { $0.parts.contains { $0.text?.contains(/\{(next|previous)?lyric\}/.ignoresCase()) == true } }
        || script?.contains(/\.lyrics?\b/) == true
    private(set) lazy var showsVideo =
        layouts.values.contains { $0.names.contains("video") } || script?.contains(/\.video\s*\(/) == true
    func tone(_ part: SkinPart) -> Tone? { groups[part] }
    private var resolved = [Int: Int]()

    private init(_ name: String, glass: [Int] = [], metal: [Int] = [], groups: [SkinPart: Tone] = [:]) {
        self.name = name
        self.groups = groups
        self.glass = glass
        self.metal = metal
        folder = nil
        isLoaded = true
        art = [:]
        meter = name == "Good Ol' Winamp" ? [0xed1e00, 0xe9a600, 0xf4e800, 0x53e600, 0x00e000] : []
        corners = nil
        onePlayButton = false
        layouts = [:]
        margins = [:]
        fonts = [:]
        sounds = [:]
        script = nil
        rows = [:]
        heights = [:]
        menu = SkinMenuStyle()
        visualizers = []
    }
    init(_ name: String, folder: URL, tones: [SkinPart: Tone], content: SkinContent, isLoaded: Bool = true) {
        self.name = name
        self.folder = folder
        self.isLoaded = isLoaded
        art = content.art
        meter = content.meter
        corners = content.corners
        onePlayButton = content.onePlayButton
        layouts = content.layouts
        margins = content.margins
        fonts = content.fonts
        sounds = content.sounds
        script = content.script
        rows = content.rows
        heights = content.heights
        menu = content.menu
        visualizers = content.visualizers
        groups = tones
        glass = []
        metal = []
    }

    func rgb(_ source: Int, _ part: SkinPart = .body) -> Int {
        if let tone = groups[part] { return tone.rgb(source) }
        guard !glass.isEmpty else { return source }
        if let color = resolved[source] { return color }
        let red = source >> 16
        let green = (source >> 8) & 255
        let blue = source & 255
        // Preserve the orange bolt and other non-skin signal colors.
        guard blue >= red, blue >= green else { return source }
        let light = (54 * red + 183 * green + 19 * blue) / 256
        let stops = [0, 24, 60, 120, 188, 255]
        let high = stops.firstIndex(where: { $0 > light }) ?? 5
        let low = high - 1
        let fraction = Double(light - stops[low]) / Double(stops[high] - stops[low])
        let saturation = min(1, max(0, Double(blue - red - 20) / 38))
        func channel(_ shift: Int) -> Int {
            func shade(_ palette: [Int]) -> Double {
                let first = (palette[low] >> shift) & 255
                let last = (palette[high] >> shift) & 255
                return Double(first) + fraction * Double(last - first)
            }
            return Int((shade(metal) * (1 - saturation) + shade(glass) * saturation).rounded())
        }
        let color = (channel(16) << 16) | (channel(8) << 8) | channel(0)
        resolved[source] = color
        return color
    }
}

extension NSColor {
    var luminance: CGFloat {
        let c = usingColorSpace(.sRGB) ?? .black
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722
            * linear(c.blueComponent)
    }
    // The built-in artwork uses pure white for its highlights. On an installed skin they
    // follow the surface, which may be dark.
    static func shine(_ part: SkinPart = .body) -> NSColor {
        SkinTheme.current.isInstalled ? NSColor(0xffffff, part) : .white
    }
    // Some original presets use light backgrounds. Keep interactive text legible
    // even when a menu, list or search field uses a different material.
    func legible(on surface: NSColor, minimum: CGFloat = 3) -> NSColor {
        guard SkinTheme.current.isPreset, !SkinTheme.current.isInstalled else { return self }
        let bg = surface.luminance
        let fg = luminance
        guard (max(fg, bg) + 0.05) / (min(fg, bg) + 0.05) < minimum else { return self }
        return bg > 0.179 ? .black : .white
    }
    static var caseInk: NSColor { NSColor(0x131929, .text).legible(on: NSColor(0xd2d9e6)) }
    static var menuInk: NSColor { NSColor(0x000000, .menuInk).legible(on: NSColor(0xeff2f7, .menu)) }
    static var keyInk: NSColor { NSColor(0x000000, .keyInk).legible(on: NSColor(0xe4e7ef, .key)) }
    static var windowKeyInk: NSColor {
        guard SkinTheme.current.isInstalled else { return NSColor(0x111523) }
        return NSColor(0xe0e5ef, .trim).luminance > 0.179 ? .black : .white
    }
    static var lcdInk: NSColor {
        NSColor(0xffffff, .digits).legible(on: NSColor(0x294980, .display), minimum: 4.5)
    }
    static var listFace: NSColor { NSColor(0x1c3d7d, .list) }
    static var selectedFace: NSColor { NSColor(0x6788c9, .selection) }
    static func rowInk(selected: Bool, playing: Bool = false) -> NSColor {
        var color =
            playing ? NSColor(0xb0d8ff, .playing) : NSColor(0xffffff, selected ? .selectedInk : .listInk)
        if selected && playing && SkinTheme.current.isInstalled {
            let (ink, face) = (color.luminance, NSColor.selectedFace.luminance)
            if (max(ink, face) + 0.05) / (min(ink, face) + 0.05) < 3 { color = NSColor(0xffffff, .selectedInk) }
        }
        return color.legible(on: selected ? .selectedFace : .listFace, minimum: 4.5)
    }
}
