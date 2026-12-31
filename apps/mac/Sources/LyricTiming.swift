import AVFoundation
import NaturalLanguage
import Speech

struct LyricLine: Codable {
    struct Mark: Codable {
        var place: Int
        var time: Double
    }
    var text: String
    var marks: [Mark]
    var start: Double { marks[0].time }
    func time(at place: Int) -> Double {
        guard let next = marks.firstIndex(where: { $0.place >= place }) else { return marks.last!.time }
        guard next > 0, marks[next].place > place else { return marks[next].time }
        let a = marks[next - 1], b = marks[next]
        return a.time + (b.time - a.time) * Double(place - a.place) / Double(b.place - a.place)
    }
}

struct LyricSheet: Codable {
    static let flag = "--match-lyrics"
    var versions: [String]
    var timed: [LyricLine]?
    var checked = false
    // Seconds someone moved these lyrics earlier.
    var shift: Double?

    init(versions: [String]) { self.versions = versions }
    init?(_ file: URL) {
        guard let data = try? Data(contentsOf: file),
            let sheet = try? JSONDecoder().decode(LyricSheet.self, from: data), !sheet.versions.isEmpty
        else { return nil }
        self = sheet
    }
    func save(to file: URL) {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    static func matchIfRequested() {
        let arguments = CommandLine.arguments
        guard arguments.count == 4, arguments[1] == flag else { return }
        guard #available(macOS 26, *) else { exit(1) }
        Task {
            let file = URL(fileURLWithPath: arguments[3])
            guard var sheet = LyricSheet(file) else { exit(1) }
            let versions = sheet.versions.map(LyricTiming.parse)
            do {
                if let heard = try await LyricTiming.listen(to: URL(fileURLWithPath: arguments[2]), for: versions[0]) {
                    sheet.timed = LyricTiming.best(of: versions, heard: heard)
                }
                sheet.checked = true
                sheet.save(to: file)
                exit(0)
            } catch {
                exit(1)
            }
        }
        dispatchMain()
    }
}

// Published lyrics are often half a second off, so the song itself decides when each word is sung.
enum LyricTiming {
    struct Heard {
        var word: String
        var start: Double
        var end: Double
        // After a pause the recognizer starts a word too early, but its end stays right.
        var steady: Bool { end - start < 0.45 }
    }
    private struct Token {
        var word: String
        var line: Int
        var place: Int
        var time: Double
    }

    static func parse(_ text: String) -> [LyricLine] {
        var shift = 0.0
        var lines: [(time: Double, text: String)] = []
        for line in text.split(whereSeparator: \.isNewline) where line.count < 1000 {
            if lines.count > 2000 { break }
            if let offset = line.firstMatch(of: /^\[offset:\s*([+-]?\d+)\]/) {
                shift = max(-60, min(60, (Double(offset.1) ?? 0) / 1000))
            }
            var rest = line
            var times: [Double] = []
            while let stamp = rest.prefixMatch(of: /\s*\[(\d{1,4}):(\d{1,4}(?:[.:]\d+)?)\]/) {
                let seconds = Double(stamp.2.replacing(":", with: ".")) ?? 0
                times.append((Double(stamp.1) ?? 0) * 60 + seconds)
                rest = rest[stamp.range.upperBound...]
            }
            var words = rest.replacing(/<\d+:\d+(?:[.:]\d+)?>/, with: "").trimmingCharacters(in: .whitespaces)
            for (fancy, simple) in [("’", "'"), ("‘", "'"), ("“", "\""), ("”", "\""), ("…", "..."), ("–", "-"), ("—", "-")] {
                words = words.replacingOccurrences(of: fancy, with: simple)
            }
            lines += times.map { ($0, words) }
        }
        lines.sort { $0.time < $1.time }
        return lines.indices.compactMap { i in
            let (time, text) = lines[i]
            guard !text.isEmpty else { return nil }
            let next = i + 1 < lines.count ? lines[i + 1].time : .infinity
            let end = max(time + 0.05, min(next - 0.05, time + max(1, Double(text.count) * 0.08)))
            return LyricLine(
                text: text,
                marks: [.init(place: 0, time: time - shift), .init(place: text.count, time: end - shift)])
        }
    }

    // The version that follows the singing most closely, moved to match it.
    static func best(of versions: [[LyricLine]], heard: [Heard]) -> [LyricLine]? {
        versions.compactMap { align($0, heard: heard) }.min { $0.error < $1.error }?.lines
    }

    private static func align(_ lines: [LyricLine], heard: [Heard]) -> (lines: [LyricLine], error: Double)? {
        let tokens = lines.enumerated().flatMap { i, line in
            words(line.text).enumerated().map { j, word in
                Token(word: word.text, line: i, place: word.place, time: line.start + Double(j) * 0.25)
            }
        }
        let pairs = match(tokens, heard)
        let offsets = pairs.compactMap { token, sound -> (line: Int, offset: Double)? in
            let token = tokens[token], sound = heard[sound]
            return token.place == 0 && sound.steady ? (token.line, sound.start - token.time) : nil
        }
        guard offsets.count >= 8, pairs.count * 4 >= tokens.count else { return nil }
        let shifts = lines.indices.map { line in
            median(offsets.sorted { abs($0.line - line) < abs($1.line - line) }.prefix(11).map(\.offset))
        }
        let error = median(offsets.map { abs($0.offset - shifts[$0.line]) }) / Double(offsets.count).squareRoot()
        var result = lines
        for i in lines.indices {
            let start = lines[i].start + shifts[i]
            let next = i + 1 < lines.count ? lines[i + 1].start + shifts[i + 1] : .infinity
            var marks = [LyricLine.Mark(place: 0, time: start)]
            var finish: Double?
            for (token, sound) in pairs where tokens[token].line == i {
                let token = tokens[token], sound = heard[sound]
                let time = sound.steady ? sound.start : sound.end - 0.25
                guard token.place > 0, time > marks.last!.time + 0.05, time < next - 0.05 else { continue }
                marks.append(.init(place: token.place, time: time))
                finish = sound.end
            }
            let last = marks.last!
            let left = Double(lines[i].text.count - last.place)
            let guess = max(finish ?? 0, last.time + max(0.2, left * 0.07))
            marks.append(.init(place: lines[i].text.count, time: max(last.time + 0.02, min(guess, next - 0.02))))
            result[i].marks = marks
        }
        return (result, error)
    }

    // The longest run of words both agree on, never pairing a word with a repeat of it elsewhere in the song.
    private static func match(_ tokens: [Token], _ heard: [Heard]) -> [(Int, Int)] {
        guard tokens.count * heard.count < 50_000_000 else { return [] }
        let width = heard.count + 1
        var score = [Float](repeating: 0, count: (tokens.count + 1) * width)
        var step = [UInt8](repeating: 0, count: score.count)
        for i in tokens.indices {
            for j in heard.indices {
                let at = (i + 1) * width + j + 1
                let up = score[at - width], left = score[at - 1]
                (score[at], step[at]) = up >= left ? (up, 1) : (left, 2)
                guard abs(heard[j].start - tokens[i].time) < 5, tokens[i].word == heard[j].word else { continue }
                let both = score[at - width - 1] + (step[at - width - 1] == 3 ? 1.5 : 1)
                if both > score[at] { (score[at], step[at]) = (both, 3) }
            }
        }
        var pairs: [(Int, Int)] = []
        var i = tokens.count, j = heard.count
        while i > 0, j > 0 {
            switch step[i * width + j] {
            case 3:
                i -= 1
                j -= 1
                pairs.append((i, j))
            case 2: j -= 1
            default: i -= 1
            }
        }
        return pairs.reversed()
    }

    private static func words(_ text: String) -> [(text: String, place: Int)] {
        var words: [(text: String, place: Int)] = []
        var open = false
        for (place, letter) in text.enumerated() where letter != "'" && letter != "’" {
            let plain = String(letter).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            if letter.unicodeScalars.contains(where: { $0.properties.isIdeographic || (0x3040...0x30ff).contains($0.value) }) {
                words.append((plain, place))
                open = false
            } else if letter.isLetter || letter.isNumber {
                if open { words[words.count - 1].text += plain } else { words.append((plain, place)) }
                open = true
            } else {
                open = false
            }
        }
        if let first = words.first, first.place > 0 { words[0].place = 0 }
        return words
    }
    private static func median(_ values: [Double]) -> Double {
        values.sorted()[values.count / 2]
    }

    @available(macOS 26, *)
    static func listen(to file: URL, for lyrics: [LyricLine]) async throws -> [Heard]? {
        let known = await SpeechTranscriber.supportedLocales
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = Set(known.compactMap(\.language.languageCode?.identifier)).flatMap {
            $0 == "zh" ? [.simplifiedChinese, .traditionalChinese] : [NLLanguage($0)]
        }
        recognizer.processString(lyrics.map(\.text).joined(separator: "\n"))
        guard let language = recognizer.dominantLanguage?.rawValue,
            let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)),
            known.contains(where: { $0.identifier == locale.identifier })
        else { return nil }
        let transcriber = SpeechTranscriber(
            locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let heard = { () async throws -> [Heard] in
            var heard: [Heard] = []
            for try await result in transcriber.results {
                for run in result.text.runs {
                    guard let time = run.audioTimeRange else { continue }
                    heard += words(String(result.text[run.range].characters)).map {
                        Heard(word: $0.text, start: time.start.seconds, end: time.end.seconds)
                    }
                }
            }
            return heard
        }()
        if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: file)) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await heard
    }
}
