import AppKit

// Resolve each material before drawing. The glass has stronger color than
// the brushed case, and the mesh renderer still computes its own reflections.
final class SkinTheme {
    static let all = [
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
        SkinTheme(
            "Grapefruit",
            glass: [0x000000, 0x360f1a, 0x78283d, 0xc04a5a, 0xffada1, 0xffffff],
            metal: [0x000000, 0x31131c, 0x682e40, 0xa35867, 0xec9a97, 0xfff1de]),
        SkinTheme(
            "Grapes",
            glass: [0x000000, 0x260b34, 0x542270, 0x9a59c8, 0xd0a4ff, 0xffffff],
            metal: [0x000000, 0x2f073e, 0x57236c, 0x794399, 0x9b59c7, 0xc687f4]),
        SkinTheme(
            "Halloween",
            glass: [0x000000, 0x301205, 0x773205, 0xc65a0b, 0xffaa31, 0xfff4c6],
            metal: [0x000000, 0x221714, 0x48322b, 0x73524a, 0xd69455, 0xffe1a2]),
        SkinTheme(
            "HaXb0X",
            glass: [0x000000, 0x142207, 0x28470a, 0x56821a, 0xa6ef31, 0xf7ffda],
            metal: [0x000000, 0x111812, 0x334333, 0x617261, 0xa9b8a3, 0xecf6dd]),
    ]
    static var current = all[0]
    let name: String
    private let glass, metal: [Int]
    private var resolved = [Int: Int]()

    private init(_ name: String, glass: [Int] = [], metal: [Int] = []) {
        self.name = name
        self.glass = glass
        self.metal = metal
    }

    func rgb(_ source: Int) -> Int {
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
