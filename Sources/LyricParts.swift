import AppKit

// One lyric at a time, holding still. A line too long for the display comes in parts.
struct LyricParts {
    var key = ""
    private var parts: [(text: String, start: Double)] = []

    init() {}
    init(key: String, lines: [LyricLine], width: CGFloat, make: (String) -> TickerLine) {
        self.key = key
        for line in lines {
            for (text, place) in Self.split(line.text, to: width, make) {
                parts.append((text, line.time(at: place)))
            }
        }
    }

    // Parts of similar length, so that no word is left to flash by on its own.
    private static func split(
        _ text: String, to width: CGFloat, _ make: (String) -> TickerLine
    ) -> [(text: String, place: Int)] {
        guard make(text).width > width else { return [(text, 0)] }
        let letters = Array(text)
        func parts(_ limit: CGFloat) -> [(text: String, place: Int)] {
            var parts: [(text: String, place: Int)] = []
            var start = 0
            while start < letters.count {
                var end = start, fits = start + 1
                for i in start + 1...letters.count where i == letters.count || letters[i] == " " {
                    guard make(String(letters[start..<i])).width <= limit else { break }
                    end = i
                }
                if end == start {
                    while fits < letters.count, make(String(letters[start...fits])).width <= limit { fits += 1 }
                    end = fits
                }
                parts.append((String(letters[start..<end]), start))
                start = end
                while start < letters.count, letters[start] == " " { start += 1 }
            }
            return parts
        }
        var best = parts(width)
        for share in stride(from: 0.9, to: 0.4, by: -0.1) {
            let tighter = parts(width * share)
            guard tighter.count == best.count else { break }
            best = tighter
        }
        return best
    }

    // Each part appears just before it is sung, with a moment to read it.
    func text(at time: Double) -> String? {
        parts.last { $0.start - 0.15 <= time }?.text
    }
}
