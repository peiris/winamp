import AppKit

// Winamp Modern's menu face: capitals are nine cells tall, with two more for descenders.
// The column masks describe vertical strokes, with the low bit at the top.
enum SkinType {
    private static let menuLetters: [Character: [Int]] = [
        "F": [511, 17, 17, 17, 1], "P": [511, 17, 17, 17, 17, 14], "O": [254, 257, 257, 257, 257, 254],
        "V": [3, 28, 96, 384, 96, 28, 3], "H": [511, 16, 16, 16, 16, 511],
        "S": [142, 273, 273, 273, 273, 226],
        "a": [192, 296, 296, 296, 496], "e": [240, 296, 296, 296, 176], "i": [505], "l": [511],
        "n": [504, 16, 8, 8, 496], "o": [240, 264, 264, 264, 240], "p": [2040, 264, 264, 264, 240],
        "r": [504, 16, 8, 8], "s": [144, 296, 328, 144], "t": [254, 264],
        "w": [120, 384, 96, 24, 96, 384, 120], "y": [1024, 1144, 896, 128, 120],
    ]
    // Whole Retina pixels, mirrored around the middle so that symmetric letters stay symmetric.
    private static func positions(_ count: Int) -> [CGFloat] {
        let last = count - 1
        // An odd number of cells needs an even length, so that the middle stroke has its own pixels.
        let end = count == 3 ? 6 : last % 2 == 0 ? 2 * (CGFloat(last) * 1.2).rounded() : (CGFloat(last) * 2.4).rounded()
        return (0..<count).map { i in
            let near = (CGFloat(min(i, last - i)) * 2.4).rounded()
            let middle = 2 * i == last
            return (middle ? end / 2 : 2 * i < last ? near : end - near) / 2
        }
    }
    // Strokes stay one point thick while the letter around them grows by a fifth.
    @discardableResult
    static func strokes(_ columns: [Int], x: CGFloat, tall: Int, into path: CGMutablePath) -> CGFloat {
        guard !columns.isEmpty else { return 0 }
        let across = positions(columns.count)
        var down = positions(tall)
        for i in 1...3 { down.append(down[tall - 1] + CGFloat(i) + 0.5 * CGFloat(i / 2)) }
        func lit(_ column: Int, _ row: Int) -> Bool {
            columns.indices.contains(column) && row >= 0 && columns[column] & (1 << row) != 0
        }
        for column in columns.indices {
            for row in down.indices where lit(column, row) {
                let left = x + across[column]
                let top = down[row]
                path.addRect(R(left, top, 1, 1))
                if lit(column, row + 1) { path.addRect(R(left, top, 1, down[row + 1] - top + 1)) }
                guard column + 1 < columns.count else { continue }
                let right = x + across[column + 1]
                if lit(column + 1, row) { path.addRect(R(left, top, right - left + 1, 1)) }
                if lit(column + 1, row + 1), !lit(column, row + 1), !lit(column + 1, row) {
                    let low = down[row + 1]
                    path.addLines(between: [
                        P(x: left, y: top), P(x: left + 1, y: top), P(x: right + 1, y: low),
                        P(x: right + 1, y: low + 1), P(x: right, y: low + 1), P(x: left, y: top + 1),
                    ])
                    path.closeSubpath()
                }
                if lit(column + 1, row - 1), !lit(column, row - 1), !lit(column + 1, row) {
                    let high = down[row - 1]
                    path.addLines(between: [
                        P(x: left, y: top), P(x: right, y: high), P(x: right + 1, y: high),
                        P(x: right + 1, y: high + 1), P(x: left + 1, y: top + 1), P(x: left, y: top + 1),
                    ])
                    path.closeSubpath()
                }
            }
        }
        return across[columns.count - 1] + 1
    }
    private static let headings: [String: CGPath] = {
        var result = [String: CGPath]()
        for word in ["File", "Play", "Options", "View", "Help", "Playlist", "Sort"] {
            let path = CGMutablePath()
            var x: CGFloat = 0
            for (index, c) in word.enumerated() {
                let columns = menuLetters[c]!
                if c == "y" { x -= 1 }
                let width = strokes(columns, x: x, tall: 9, into: path)
                if index == (word == "View" ? 1 : 0) {
                    let pad: CGFloat = c == "i" ? 1 : 0
                    path.addRect(R(x - pad, 12, width + 2 * pad, 1))
                }
                x += width + 1.5
            }
            result[word] = path
        }
        return result
    }()
    static func heading(_ name: String, in rect: R) {
        if let font = SkinTheme.current.fitted(name, .menu, 13, rect.width) {
            label(name, rect, 13, .menuInk, center: true, menuFont: font)
            return
        }
        guard let path = headings[name], let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: floor(rect.midX - path.boundingBoxOfPath.width / 2), y: rect.minY + 3.5)
        SkinPreview.read(name, path.boundingBoxOfPath, .menuInk)
        ctx.setFillColor(NSColor.menuInk.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }
}

// A title is laid out once, even when it scrolls. Each lit cell is a vector square.
// In the main display, digits give the cell columns for each row, two cells apart.
// Extra rows between the normal rows form diagonals and punctuation.
struct TickerLine {
    // Two cells are 2.5 points, which is a whole number of Retina pixels.
    private static func dot(_ cell: Int) -> CGFloat { (CGFloat(cell) * 2.5).rounded(.down) / 2 }
    private static let main: [Character: CGPath] = {
        let rows: [Character: String] = [
            "A": "35 17 1357 17 17", "B": "135 15 1357 17 1357", "C": "357 1 1 1 357",
            "D": "135 17 17 17 135", "E": "1357 1 135 1 1357", "F": "1357 1 135 1 1",
            "G": "357 1 157 17 357", "H": "17 17 1357 17 17", "I": "246 4 4 4 246",
            "J": "57 7 7 17 35", "K": "17 15 135 17 17", "L": "1 1 1 1 1357",
            "M": "17 1357 147 17 17", "N": "17 137 157 17 17", "O": "35 17 17 17 35",
            "P": "135 17 135 1 1", "Q": "35 17 17 157 357", "R": "135 17 135 17 17",
            "S": "35 - 35 - 35", "T": "1357 4 4 4 4", "U": "17 17 17 17 35",
            "V": "17 17 17 35 4", "W": "147 147 147 147 357", "X": "17 35 4 35 17",
            "Y": "17 17 35 4 4", "Z": "1357 5 4 3 1357",
            "0": "35 17 17 17 35", "1": "35 5 5 5 5", "2": "35 - 35 1 1357",
            "3": "135 7 35 7 135", "4": "17 17 1357 7 7", "5": "1357 1 135 - 135",
            "6": "357 1 1357 17 35", "7": "1357 17 5 5 5", "8": "35 - 35 - 35", "9": "35 17 1357 7 135",
            " ": "", "-": "- - 246", "(": "4 3 3 3 4", ")": "4 5 5 5 4", "'": "",
            ".": "- - - - 2", ",": "- - - - 4 4", ":": "- 4 - 4", ";": "- 4 - 4 3", "!": "4 4 4 - 4",
            "?": "1357 7 357 - 3", "+": "- 4 246 4", "=": "- 246 - 246", "/": "6 5 4 3 2",
            "\\": "2 3 4 5 6", "[": "35 3 3 3 35", "]": "35 5 5 5 35", "_": "- - - - 1357",
            "<": "6 4 2 4 6", ">": "2 4 6 4 2", "%": "136 135 4 357 257", "#": "35 1357 35 1357 35",
            "&": "35 15 35 157 357", "$": "35 13 35 57 35", "@": "35 17 157 15 357", "\"": "25 25",
            "•": "- - 35", "*": "- 26 4 26", "|": "4 4 4 4 4", "^": "4 26", "~": "- - 35 57",
            "Ä": "- 17 1357 17 17", "Ö": "- 17 17 17 35", "Ü": "- 17 17 17 35",
        ]
        let between: [Character: String] = [
            "S": "- 17 1 7 17", "0": "- - 3 5", "2": "- 17 7", "5": "- - - 7 7", "8": "- 17 17 17 17",
            "(": "6 - - - - 6", ")": "2 - - - - 2", "'": "4 4", "$": "4 - - - - 4",
            "Ä": "26 35", "Ö": "26 35", "Ü": "26",
        ]
        var result = [Character: CGPath]()
        for (c, pattern) in rows {
            let path = CGMutablePath()
            for (offset, lines) in [(0, pattern), (-1, between[c] ?? "")] {
                for (row, columns) in lines.split(separator: " ").enumerated() {
                    for x in columns.compactMap(\.wholeNumberValue) {
                        path.addRect(R(dot(x), dot(2 * row + offset), 1.5, 1.5))
                    }
                }
            }
            result[c] = path
        }
        return result
    }()
    // Windowshade uses a compact, continuous five-by-seven face.
    private static let compact: [Character: CGPath] = {
        let columns: [Character: [Int]] = [
            "A": [126, 17, 17, 17, 126], "B": [127, 73, 73, 73, 54], "C": [62, 65, 65, 65, 34],
            "D": [127, 65, 65, 65, 62],
            "E": [127, 73, 73, 73, 65], "F": [127, 9, 9, 9, 1], "G": [62, 65, 65, 81, 50],
            "H": [127, 8, 8, 8, 127],
            "I": [0, 65, 127, 65], "J": [32, 64, 64, 64, 63], "K": [127, 8, 20, 34, 65],
            "L": [127, 64, 64, 64, 64],
            "M": [127, 2, 4, 2, 127], "N": [127, 2, 4, 8, 127], "O": [62, 65, 65, 65, 62],
            "P": [127, 9, 9, 9, 6],
            "Q": [62, 65, 81, 33, 94], "R": [127, 9, 25, 41, 70], "S": [38, 73, 73, 73, 50],
            "T": [1, 1, 127, 1, 1],
            "U": [63, 64, 64, 64, 63], "V": [31, 32, 64, 32, 31], "W": [127, 32, 16, 32, 127],
            "X": [99, 20, 8, 20, 99],
            "Y": [3, 4, 120, 4, 3], "Z": [97, 81, 73, 69, 67],
            "0": [62, 81, 73, 69, 62], "1": [0, 66, 127, 64], "2": [98, 81, 73, 73, 70],
            "3": [34, 65, 73, 73, 54],
            "4": [24, 20, 18, 127, 16], "5": [39, 69, 69, 69, 57], "6": [62, 73, 73, 73, 50],
            "7": [1, 113, 9, 5, 3],
            "8": [54, 73, 73, 73, 54], "9": [38, 73, 73, 73, 62], " ": [], "-": [0, 8, 8, 8], "'": [0, 0, 3],
            "(": [0, 28, 34, 65], ")": [0, 65, 34, 28], ".": [0, 0, 64], ",": [0, 128, 96], ":": [0, 0, 36],
            "!": [0, 0, 95], "?": [2, 1, 81, 9, 6], "/": [32, 16, 8, 4, 2], "+": [8, 8, 62, 8, 8],
            "•": [0, 8, 28, 8],
            "[": [0, 127, 65, 65], "]": [0, 65, 65, 127], "&": [54, 73, 85, 34, 80],
            "%": [35, 19, 8, 100, 98],
            "_": [64, 64, 64, 64, 64], "#": [20, 127, 20, 127, 20], "\"": [0, 3, 0, 3],
        ]
        return columns.mapValues { cols in
            let path = CGMutablePath()
            SkinType.strokes(cols, x: 0, tall: 7, into: path)
            return path
        }
    }()
    private static let substitutes: [Character: Character] = [
        "‘": "'", "’": "'", "“": "\"", "”": "\"", "–": "-", "—": "-", "−": "-", "‑": "-", " ": " ", "\n": " ",
        "\t": " ",
    ]
    let title: String
    let shaded: Bool
    let width: CGFloat
    private let path: CGPath
    private let fallback: [(CGFloat, NSAttributedString)]
    private let custom: SkinLine?
    init(
        _ title: String, shaded: Bool, role: SkinFontRole? = nil, font: SkinFont? = nil, size: CGFloat? = nil,
        height: CGFloat? = nil
    ) {
        self.title = title
        self.shaded = shaded
        if let font = font ?? role.flatMap({ SkinTheme.current.face($0) }) {
            let size = size ?? (shaded ? 11 : 14.5)
            let line = SkinLine(title, font: font, size: size, height: height ?? size)
            custom = line
            width = line.width
            fallback = []
            path = CGMutablePath()
            return
        }
        custom = nil
        let face = shaded ? Self.compact : Self.main
        let path = CGMutablePath()
        var x: CGFloat = 0
        var fallback = [(CGFloat, NSAttributedString)]()
        var run = ""
        func flush() {
            guard !run.isEmpty else { return }
            let text = NSAttributedString(
                string: run,
                attributes: [
                    .font: NSFont.systemFont(ofSize: shaded ? 11 : 13), .foregroundColor: NSColor.white,
                ])
            fallback.append((x, text))
            x += ceil(text.size().width)
            run = ""
        }
        for c in title.uppercased() {
            if let glyph = face[Self.substitutes[c] ?? c] {
                flush()
                path.addPath(glyph, transform: CGAffineTransform(translationX: x, y: 0))
                x += shaded ? 7 : 11.5
            } else {
                run.append(c)
            }
        }
        flush()
        self.fallback = fallback
        self.path = path
        width = x
    }
    func draw(x: CGFloat, midY: CGFloat, ink: NSColor = .white) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        if let custom {
            custom.draw(x: x, midY: midY, ink: ink)
            return
        }
        ctx.saveGState()
        ctx.translateBy(x: x.rounded(), y: floor(midY - (shaded ? 4 : 5.5)))
        SkinPreview.read(title, path.boundingBoxOfPath, ink)
        // At fractional zoom, preserve each column's coverage. Rounding every
        // edge to whole pixels can make one stem twice the weight of its neighbor.
        ctx.setFillColor(ink.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
        for (offset, text) in fallback {
            let run = NSMutableAttributedString(attributedString: text)
            run.addAttribute(.foregroundColor, value: ink, range: NSRange(location: 0, length: run.length))
            run.draw(at: P(x: x.rounded() + offset, y: midY - text.size().height / 2))
        }
    }
}

extension SkinType {
    // Five-cell legends used by the format badges and the playlist time display.
    private static let letters: [Character: [Int]] = [
        "0": [31, 17, 31], "1": [2, 31], "2": [29, 21, 23], "3": [21, 21, 31], "4": [7, 4, 31],
        "5": [23, 21, 29],
        "6": [31, 21, 29], "7": [1, 1, 31], "8": [31, 21, 31], "9": [23, 21, 31], ":": [10],
        "/": [16, 12, 3],
        "+": [4, 14, 4], "-": [4, 4, 4], "–": [4, 4, 4], "K": [31, 4, 27], "B": [31, 21, 10],
        "P": [31, 5, 7],
        "S": [23, 21, 29], "H": [31, 4, 31], "Z": [25, 21, 19], "T": [1, 31, 1], "E": [31, 21, 17],
        "R": [31, 5, 27],
        "O": [31, 17, 31], "M": [31, 2, 4, 2, 31], "N": [31, 2, 4, 31], "Q": [15, 9, 31],
        "Y": [3, 28, 3],
        "U": [31, 16, 31], "A": [30, 5, 30], "V": [7, 24, 7], "I": [17, 31, 17], "D": [31, 17, 14],
        "C": [31, 17, 17], "F": [31, 5, 1], "G": [31, 17, 29],
    ]
    static func micro(_ text: String, in r: R, ink: NSColor, as name: String? = nil) {
        if let name {
            caption(name, text, in: r, ink: ink, size: r.height, center: true) { micro(text, in: r, ink: ink) }
            return
        }
        if let font = SkinTheme.current.face(.display) {
            let line = SkinLine(text, font: font, size: r.height, height: r.height)
            let scale = min(1, r.width / max(1, line.width))
            guard let cg = NSGraphicsContext.current?.cgContext else { return }
            cg.saveGState()
            cg.translateBy(x: r.midX - line.width * scale / 2, y: r.midY)
            cg.scaleBy(x: scale, y: scale)
            line.draw(x: 0, midY: 0, ink: ink)
            cg.restoreGState()
            return
        }
        let path = CGMutablePath()
        var x: CGFloat = 0
        for c in text {
            let glyph = letters[c] ?? [0, 0]
            x += strokes(glyph, x: x, tall: 5, into: path) + 1
        }
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        let scale = min(1, r.width / max(1, x - 1))
        ctx.translateBy(x: (r.midX - (x - 1) * scale / 2).rounded(), y: (r.midY - 3).rounded())
        ctx.scaleBy(x: scale, y: 1)
        SkinPreview.read(text, path.boundingBoxOfPath, ink)
        ctx.setFillColor(ink.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }
}
