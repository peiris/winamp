import AVFoundation

enum TagField: String, CaseIterable, Codable {
    case title, artist, album, albumArtist, year, track, disc, genre, comment

    var name: String {
        switch self {
        case .albumArtist: return "Album Artist"
        case .track: return "Track #"
        case .disc: return "Disc #"
        default: return rawValue.capitalized
        }
    }
    fileprivate var id3: (long: String, short: String) {
        switch self {
        case .title: return ("TIT2", "TT2")
        case .artist: return ("TPE1", "TP1")
        case .album: return ("TALB", "TAL")
        case .albumArtist: return ("TPE2", "TP2")
        case .year: return ("TYER", "TYE")
        case .track: return ("TRCK", "TRK")
        case .disc: return ("TPOS", "TPA")
        case .genre: return ("TCON", "TCO")
        case .comment: return ("COMM", "COM")
        }
    }
    fileprivate var vorbis: [String] {
        switch self {
        case .albumArtist: return ["ALBUMARTIST", "ALBUM ARTIST"]
        case .year: return ["DATE", "YEAR"]
        case .track: return ["TRACKNUMBER"]
        case .disc: return ["DISCNUMBER"]
        case .comment: return ["COMMENT", "DESCRIPTION"]
        default: return [rawValue.uppercased()]
        }
    }
    fileprivate var mp4: String {
        switch self {
        case .title: return "©nam"
        case .artist: return "©ART"
        case .album: return "©alb"
        case .albumArtist: return "aART"
        case .year: return "©day"
        case .track: return "trkn"
        case .disc: return "disk"
        case .genre: return "©gen"
        case .comment: return "©cmt"
        }
    }
    fileprivate var riff: String? {
        [.title: "INAM", .artist: "IART", .album: "IPRD", .year: "ICRD", .genre: "IGNR", .comment: "ICMT",
         .track: "ITRK"][self]
    }
}

struct Tags: Codable, Equatable {
    var values: [String: String] = [:]
    var gain: Double?
    var rating: Int?
    subscript(_ field: TagField) -> String {
        get { values[field.rawValue] ?? "" }
        set {
            let text = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            values[field.rawValue] = text.isEmpty ? nil : text
        }
    }
}

struct TagFailure: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

struct TagFile {
    var tags = Tags()
    var art: Data?
    private let url: URL
    private let data: Data
    private let kind: Kind
    private enum Kind { case id3, flac, ogg, mp4, wav, aiff, other }
    private enum Piece {
        case new(Data)
        case old(Range<Int>)
        var count: Int {
            switch self {
            case .new(let data): return data.count
            case .old(let range): return range.count
            }
        }
    }

    init(_ url: URL) throws {
        let url = url.whole
        self.url = url
        guard url.isRegularFile else { throw CocoaError(.fileReadUnknown) }
        data = try Data(contentsOf: url, options: .mappedIfSafe)
        let start = data.id3Length(at: 0)
        if data.word(start) == "fLaC" {
            kind = .flac
        } else if data.word(0) == "OggS" {
            kind = .ogg
        } else if data.word(4) == "ftyp" {
            kind = .mp4
        } else if data.word(0) == "RIFF" && data.word(8) == "WAVE" {
            kind = .wav
        } else if data.word(0) == "FORM" && ["AIFF", "AIFC"].contains(data.word(8)) {
            kind = .aiff
        } else {
            kind = ["mp3", "mp2", "mp1", "aac", "tta"].contains(url.pathExtension.lowercased()) ? .id3 : .other
        }
        switch kind {
        case .id3:
            read(ID3(data))
            readID3v1()
        case .flac: readFlac(start)
        case .ogg: readOgg()
        case .mp4: readMP4()
        case .wav, .aiff:
            for chunk in chunks() {
                if chunk.id.lowercased() == "id3 " {
                    read(ID3(data.piece(chunk.body)))
                } else if chunk.id == "LIST", data.word(chunk.body.lowerBound) == "INFO" {
                    readInfo(chunk.body)
                }
            }
        case .other: break
        }
    }

    func save(_ changes: [TagField: String]) throws {
        let pieces: [Piece]
        switch kind {
        case .id3: pieces = try id3Pieces(changes)
        case .flac: pieces = try flacPieces(changes)
        case .ogg: pieces = try oggPieces(changes)
        case .mp4: pieces = try mp4Pieces(changes)
        case .wav, .aiff: pieces = try chunkPieces(changes)
        case .other: throw TagFailure("This type of file can’t store song details.")
        }
        let files = FileManager.default
        let folder = try files.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? files.removeItem(at: folder) }
        let copy = folder.appendingPathComponent(url.lastPathComponent)
        files.createFile(atPath: copy.path, contents: nil)
        let handle = try FileHandle(forWritingTo: copy)
        for piece in pieces {
            switch piece {
            case .new(let bytes): try handle.write(contentsOf: bytes)
            case .old(let range):
                for start in stride(from: range.lowerBound, to: range.upperBound, by: 1 << 22) {
                    try handle.write(contentsOf: data.piece(start..<min(range.upperBound, start + 1 << 22)))
                }
            }
        }
        try handle.close()
        try verify(copy, changes)
        _ = try files.replaceItemAt(url, withItemAt: copy)
    }

    private func verify(_ copy: URL, _ changes: [TagField: String]) throws {
        let problem = TagFailure("The new details couldn’t be saved safely, so the file was left as it was.")
        let written = try TagFile(copy)
        for (field, value) in changes {
            var wanted = Tags()
            wanted[field] = value
            guard written.tags[field] == wanted[field] else { throw problem }
        }
        guard (written.art == nil) == (art == nil) else { throw problem }
        guard let before = try? AVAudioFile(forReading: url) else { return }
        guard let after = try? AVAudioFile(forReading: copy), after.length == before.length,
            Self.sample(before) == Self.sample(after)
        else { throw problem }
    }
    private static func sample(_ file: AVAudioFile) -> [Float] {
        let count: AVAudioFrameCount = 4096
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count) else {
            return []
        }
        var result = [Float]()
        for part in [0.1, 0.5, 0.9] {
            file.framePosition = AVAudioFramePosition(Double(file.length) * part)
            guard (try? file.read(into: buffer, frameCount: count)) != nil, let audio = buffer.floatChannelData
            else { continue }
            result += UnsafeBufferPointer(start: audio[0], count: Int(buffer.frameLength))
        }
        return result
    }

    private mutating func fill(_ field: TagField, _ value: String) {
        if tags[field].isEmpty { tags[field] = value }
    }
    private mutating func readGain(_ name: String, _ value: String) {
        let number = value.lowercased().replacingOccurrences(of: "db", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let number = Double(number) else { return }
        let gain: Double
        switch name.uppercased() {
        case "REPLAYGAIN_TRACK_GAIN": gain = number
        case "R128_TRACK_GAIN": gain = number / 256 + 5
        default: return
        }
        if (-60...60).contains(gain) { tags.gain = gain }
    }

    private mutating func read(_ id3: ID3) {
        for frame in id3.frames {
            switch frame.id {
            case "APIC": if art == nil || frame.isCover { art = frame.picture ?? art }
            case "TXXX":
                let parts = frame.strings
                if parts.count > 1 { readGain(parts[0], parts[1]) }
            case "POPM":
                let body = frame.content
                if let end = body.firstIndex(of: 0), end + 1 < body.endIndex {
                    let score = body[end + 1]
                    if score > 0 { tags.rating = score < 32 ? 1 : score < 96 ? 2 : score < 160 ? 3 : score < 224 ? 4 : 5 }
                }
            case "COMM":
                if let text = frame.comment { fill(.comment, text) }
            case "TDRC": fill(.year, String((frame.strings.first ?? "").prefix(4)))
            default:
                guard let field = TagField.allCases.first(where: { $0.id3.long == frame.id }) else { continue }
                let text = frame.strings.filter { !$0.isEmpty }.joined(separator: ", ")
                fill(field, field == .genre ? ID3.genre(text) : text)
            }
        }
    }
    private mutating func readID3v1() {
        guard let v1 = id3v1 else { return }
        func text(_ from: Int, _ length: Int) -> String {
            let bytes = data.piece(v1 + from..<v1 + from + length).prefix { $0 != 0 }
            return String(data: bytes, encoding: .windowsCP1252) ?? ""
        }
        fill(.title, text(3, 30))
        fill(.artist, text(33, 30))
        fill(.album, text(63, 30))
        fill(.year, text(93, 4))
        fill(.comment, text(97, 28))
        if data[data.startIndex + v1 + 125] == 0, data[data.startIndex + v1 + 126] != 0 {
            fill(.track, String(data[data.startIndex + v1 + 126]))
        }
        let genre = Int(data[data.startIndex + v1 + 127])
        if ID3.genres.indices.contains(genre) { fill(.genre, ID3.genres[genre]) }
    }
    private var id3v1: Int? {
        let start = data.count - 128
        return start >= 0 && data.piece(start..<start + 3) == Data("TAG".utf8) ? start : nil
    }
    private func id3Pieces(_ changes: [TagField: String]) throws -> [Piece] {
        let start = data.id3Length(at: 0)
        let tag = try ID3(data).changed(changes)
        guard let v1 = id3v1, v1 >= start else { return [.new(tag), .old(start..<data.count)] }
        var old = Data(data.piece(v1..<data.count))
        func put(_ field: TagField, _ from: Int, _ length: Int) {
            guard let value = changes[field] else { return }
            let bytes = (value.data(using: .windowsCP1252, allowLossyConversion: true) ?? Data()).prefix(length)
            old.replaceSubrange(from..<from + length, with: bytes + Data(count: length - bytes.count))
        }
        put(.title, 3, 30)
        put(.artist, 33, 30)
        put(.album, 63, 30)
        put(.year, 93, 4)
        put(.comment, 97, 28)
        if let value = changes[.track] {
            old[125] = 0
            old[126] = UInt8(clamping: Int(value.prefix { $0.isNumber }) ?? 0)
        }
        if let value = changes[.genre] {
            old[127] = ID3.genres.firstIndex { $0.lowercased() == value.lowercased() }.map(UInt8.init) ?? 255
        }
        return [.new(tag), .old(start..<v1), .new(old)]
    }

    private func chunks() -> [(id: String, all: Range<Int>, body: Range<Int>)] {
        var result: [(String, Range<Int>, Range<Int>)] = []
        var at = 12
        while at + 8 <= data.count {
            let size = kind == .wav ? data.little(at + 4) : data.big(at + 4)
            let end = min(data.count, at + 8 + size)
            let next = min(data.count, end + size % 2)
            result.append((data.word(at), at..<next, at + 8..<end))
            at = next
        }
        return result
    }
    private mutating func readInfo(_ range: Range<Int>) {
        var at = range.lowerBound + 4
        while at + 8 <= range.upperBound {
            let size = data.little(at + 4)
            let end = min(range.upperBound, at + 8 + size)
            let bytes = data.piece(at + 8..<end).prefix { $0 != 0 }
            if let field = TagField.allCases.first(where: { $0.riff == data.word(at) }) {
                let text = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .windowsCP1252) ?? ""
                fill(field, field == .year ? String(text.prefix(4)) : text)
            }
            at = end + size % 2
        }
    }
    private func chunkPieces(_ changes: [TagField: String]) throws -> [Piece] {
        let all = chunks()
        let old = all.first { $0.id.lowercased() == "id3 " }
        var tag = try ID3(old.map { data.piece($0.body) } ?? Data()).changed(seeded(changes))
        if tag.count % 2 == 1 { tag.append(0) }
        let size = kind == .wav ? Data(little: tag.count) : Data(big: tag.count)
        let chunk = Data((kind == .wav ? "id3 " : "ID3 ").utf8) + size + tag
        let kept = all.filter { $0.id.lowercased() != "id3 " }.map { chunk -> Piece in
            guard kind == .wav, chunk.id == "LIST", data.word(chunk.body.lowerBound) == "INFO" else {
                return .old(chunk.all)
            }
            let rest = otherInfo(chunk.body)
            return .new(Data("LIST".utf8) + Data(little: rest.count) + rest)
        }
        let length = 4 + kept.reduce(0) { $0 + $1.count } + chunk.count
        guard length < 0xffff_ffff else { throw TagFailure("This file is too large to edit.") }
        let head = data.piece(0..<4) + (kind == .wav ? Data(little: length) : Data(big: length)) + data.piece(8..<12)
        return [.new(head)] + kept + [.new(chunk)]
    }
    private func otherInfo(_ range: Range<Int>) -> Data {
        var rest = Data("INFO".utf8)
        var at = range.lowerBound + 4
        while at + 8 <= range.upperBound {
            let size = data.little(at + 4)
            let end = min(range.upperBound, at + 8 + size + size % 2)
            if !TagField.allCases.contains(where: { $0.riff == data.word(at) }) { rest += data.piece(at..<end) }
            at = end
        }
        return rest
    }
    private func seeded(_ changes: [TagField: String]) -> [TagField: String] {
        Dictionary(
            uniqueKeysWithValues: TagField.allCases.compactMap { tags[$0].isEmpty ? nil : ($0, tags[$0]) }
        ).merging(changes) { $1 }
    }

    private mutating func readFlac(_ start: Int) {
        for block in flacBlocks(start) {
            if block.type == 4 { readComments(Comments(data.piece(block.body))) }
            if block.type == 6, art == nil { art = Self.flacPicture(Data(data.piece(block.body))) }
        }
    }
    private func flacBlocks(_ start: Int) -> [(type: Int, all: Range<Int>, body: Range<Int>, last: Bool)] {
        var result: [(Int, Range<Int>, Range<Int>, Bool)] = []
        var at = start + 4
        while at + 4 <= data.count {
            let head = data.big(at)
            let size = head & 0xffffff
            guard at + 4 + size <= data.count else { break }
            let last = head >> 31 == 1
            result.append((head >> 24 & 127, at..<at + 4 + size, at + 4..<at + 4 + size, last))
            at += 4 + size
            if last { break }
        }
        return result
    }
    private func flacPieces(_ changes: [TagField: String]) throws -> [Piece] {
        let start = data.id3Length(at: 0)
        let blocks = flacBlocks(start)
        guard blocks.last?.last == true, blocks[0].type == 0 else { throw TagFailure("This FLAC file is damaged.") }
        let old = blocks.first { $0.type == 4 }
        let body = Comments(old.map { data.piece($0.body) } ?? Data()).changed(changes)
        guard body.count < 0xffffff else { throw TagFailure("The details are too long for this file.") }
        var pieces: [Piece] = [.old(0..<start + 4)]
        let kept = blocks.filter { $0.type != 4 }
        for (i, block) in kept.enumerated() {
            pieces.append(.new(Data(big: block.type << 24 | block.body.count)))
            pieces.append(.old(block.body))
            if i == 0 {
                pieces.append(.new(Data(big: 4 << 24 | body.count)))
                pieces.append(.new(body))
            }
        }
        // The last block carries a marker in its first bit.
        let head = pieces.count - 2
        if case .new(var bytes) = pieces[head] {
            bytes[0] |= 0x80
            pieces[head] = .new(bytes)
        }
        return pieces + [.old(blocks.last!.all.upperBound..<data.count)]
    }
    private mutating func readComments(_ comments: Comments) {
        for field in TagField.allCases {
            for key in field.vorbis {
                fill(field, comments.list.filter { $0.key.uppercased() == key }.map(\.value).joined(separator: ", "))
            }
        }
        tags[.year] = String(tags[.year].prefix(4))
        for (key, value) in comments.list {
            readGain(key, value)
            if key.uppercased() == "METADATA_BLOCK_PICTURE", art == nil {
                art = Data(base64Encoded: value).flatMap(Self.flacPicture)
            }
        }
    }
    private static func flacPicture(_ block: Data) -> Data? {
        var at = 4
        guard block.count > 32 else { return nil }
        at += 4 + block.big(at)
        guard at + 4 <= block.count else { return nil }
        at += 4 + block.big(at) + 16
        guard at + 4 <= block.count else { return nil }
        let size = block.big(at)
        guard size > 0, at + 4 + size <= block.count else { return nil }
        return Data(block.piece(at + 4..<at + 4 + size))
    }

    private struct Page {
        let range: Range<Int>
        let serial: Int
        let sequence: Int
        let sizes: [Int]
        var body: Int { range.lowerBound + 27 + sizes.count }
    }
    private func page(_ at: Int) -> Page? {
        guard at + 27 <= data.count, data.word(at) == "OggS" else { return nil }
        let count = Int(data[data.startIndex + at + 26])
        guard at + 27 + count <= data.count else { return nil }
        let sizes = data.piece(at + 27..<at + 27 + count).map(Int.init)
        let end = at + 27 + count + sizes.reduce(0, +)
        guard end <= data.count else { return nil }
        return Page(range: at..<end, serial: data.little(at + 14), sequence: data.little(at + 18), sizes: sizes)
    }
    private func oggHeaders() -> (packets: [Data], end: Int, serial: Int, pages: Int, opus: Bool)? {
        guard let first = page(0) else { return nil }
        let head = data.piece(first.body..<first.range.upperBound)
        let opus = head.starts(with: Data("OpusHead".utf8))
        guard opus || head.starts(with: Data([1] + "vorbis".utf8)) else { return nil }
        var packets = [Data]()
        var part = Data()
        var at = first.range.upperBound
        var pages = 0
        while packets.count < (opus ? 1 : 2), pages < 4096, let next = page(at), next.serial == first.serial {
            var body = next.body
            for size in next.sizes {
                part.append(data.piece(body..<body + size))
                body += size
                if size < 255 {
                    packets.append(part)
                    part = Data()
                }
            }
            pages += 1
            at = next.range.upperBound
        }
        guard packets.count == (opus ? 1 : 2), part.isEmpty,
            packets[0].starts(with: opus ? Data("OpusTags".utf8) : Data([3] + "vorbis".utf8))
        else { return nil }
        return (packets, at, first.serial, pages, opus)
    }
    private mutating func readOgg() {
        guard let head = oggHeaders() else { return }
        readComments(Comments(head.packets[0].piece((head.opus ? 8 : 7)..<head.packets[0].count)))
    }
    private func oggPieces(_ changes: [TagField: String]) throws -> [Piece] {
        guard let head = oggHeaders(), let first = page(0) else {
            throw TagFailure("The details in this Ogg file can’t be edited.")
        }
        let skip = head.opus ? 8 : 7
        let old = head.packets[0]
        let comments = Comments(old.piece(skip..<old.count)).changed(changes)
        var packets = head.packets
        packets[0] = Data(old.piece(0..<skip)) + comments + (head.opus ? Data() : Data([1]))
        var sizes = [Int]()
        for packet in packets {
            sizes += Array(repeating: 255, count: packet.count / 255) + [packet.count % 255]
        }
        let content = packets.reduce(Data(), +)
        var pieces: [Piece] = [.old(first.range)]
        var pages = 0
        var at = 0
        var continued = false
        for start in stride(from: 0, to: sizes.count, by: 255) {
            let part = Array(sizes[start..<min(sizes.count, start + 255)])
            let length = part.reduce(0, +)
            let ends = part.contains { $0 < 255 }
            var bytes = Data("OggS".utf8) + Data([0, continued ? 1 : 0])
            bytes += Data(repeating: ends ? 0 : 255, count: 8)
            pages += 1
            bytes += Data(little: head.serial) + Data(little: first.sequence + pages) + Data(count: 4)
            bytes += Data([UInt8(part.count)]) + Data(part.map(UInt8.init)) + content.piece(at..<at + length)
            pieces.append(.new(Self.signed(bytes)))
            at += length
            continued = part.last == 255
        }
        let shift = pages - head.pages
        guard shift != 0 else { return pieces + [.old(head.end..<data.count)] }
        at = head.end
        var batch = Data()
        while let next = page(at) {
            var bytes = Data(data.piece(next.range))
            if next.serial == head.serial {
                bytes.replaceSubrange(18..<22, with: Data(little: next.sequence + shift))
                bytes = Self.signed(bytes)
            }
            batch += bytes
            at = next.range.upperBound
        }
        guard at == data.count else { throw TagFailure("This Ogg file is damaged.") }
        return pieces + [.new(batch)]
    }
    private static let table: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i) << 24) { value, _ in value << 1 ^ (value >> 31 == 1 ? 0x04c1_1db7 : 0) }
    }
    private static func signed(_ page: Data) -> Data {
        var page = page
        page.replaceSubrange(22..<26, with: Data(count: 4))
        var sum: UInt32 = 0
        page.withUnsafeBytes { bytes in
            for byte in bytes { sum = sum << 8 ^ table[Int(sum >> 24 ^ UInt32(byte))] }
        }
        page.replaceSubrange(22..<26, with: Data(little: Int(sum)))
        return page
    }

    private struct Atom {
        let id: String
        let range: Range<Int>
        let body: Range<Int>
    }
    private func atoms(_ range: Range<Int>, in data: Data) -> [Atom] {
        var result = [Atom]()
        var at = range.lowerBound
        while at + 8 <= range.upperBound {
            var size = data.big(at)
            var head = 8
            if size == 1, at + 16 <= range.upperBound {
                size = data.big(at + 8) << 32 | data.big(at + 12)
                head = 16
            } else if size == 0 {
                size = range.upperBound - at
            }
            guard size >= head, size <= range.upperBound - at else { break }
            result.append(Atom(id: data.word(at + 4), range: at..<at + size, body: at + head..<at + size))
            at += size
        }
        return result
    }
    private func find(_ path: [String], _ range: Range<Int>) -> Atom? {
        guard let atom = atoms(range, in: data).first(where: { $0.id == path[0] }),
            path[0] != "meta" || atom.body.count >= 4
        else { return nil }
        guard path.count > 1 else { return atom }
        return find(Array(path.dropFirst()), atom.body.lowerBound + (path[0] == "meta" ? 4 : 0)..<atom.body.upperBound)
    }
    private mutating func readMP4() {
        guard let list = find(["moov", "udta", "meta", "ilst"], 0..<data.count) else { return }
        for item in atoms(list.body, in: data) {
            let parts = atoms(item.body, in: data)
            guard let value = parts.first(where: { $0.id == "data" }), value.body.count >= 8 else { continue }
            let bytes = Data(data.piece(value.body.lowerBound + 8..<value.body.upperBound))
            switch item.id {
            case "covr": if !bytes.isEmpty { art = art ?? bytes }
            case "trkn", "disk":
                guard bytes.count >= 6 else { continue }
                let number = Int(bytes[2]) << 8 | Int(bytes[3])
                let total = Int(bytes[4]) << 8 | Int(bytes[5])
                if number > 0 {
                    fill(item.id == "trkn" ? .track : .disc, total > 0 ? "\(number)/\(total)" : String(number))
                }
            case "gnre":
                if bytes.count >= 2, ID3.genres.indices.contains(Int(bytes[1]) - 1) {
                    fill(.genre, ID3.genres[Int(bytes[1]) - 1])
                }
            case "----":
                if let name = parts.first(where: { $0.id == "name" }), name.body.count > 4 {
                    readGain(
                        String(decoding: data.piece(name.body.lowerBound + 4..<name.body.upperBound), as: UTF8.self),
                        String(decoding: bytes, as: UTF8.self))
                }
            default:
                guard let field = TagField.allCases.first(where: { $0.mp4 == item.id }) else { continue }
                let text = String(decoding: bytes, as: UTF8.self)
                fill(field, field == .year ? String(text.prefix(4)) : text)
            }
        }
    }
    private static func atom(_ id: String, _ body: Data) -> Data {
        Data(big: body.count + 8) + (id.data(using: .isoLatin1) ?? Data()) + body
    }
    private func mp4Pieces(_ changes: [TagField: String]) throws -> [Piece] {
        let top = atoms(0..<data.count, in: data)
        guard let moov = top.first(where: { $0.id == "moov" }), !top.contains(where: { $0.id == "moof" }) else {
            throw TagFailure("The details in this MP4 file can’t be edited.")
        }
        func rest(_ atom: Atom?, except id: String, skip: Int = 0) -> Data {
            guard let atom else { return Data() }
            return atoms(atom.body.lowerBound + skip..<atom.body.upperBound, in: data).filter { $0.id != id }
                .reduce(Data()) { $0 + data.piece($1.range) }
        }
        let udta = find(["moov", "udta"], 0..<data.count)
        let meta = find(["moov", "udta", "meta"], 0..<data.count)
        let list = find(["moov", "udta", "meta", "ilst"], 0..<data.count)
        var items = Data()
        let replaced = Set(changes.keys.map(\.mp4)).union(changes[.genre] == nil ? [] : ["gnre"])
        for item in list.map({ atoms($0.body, in: data) }) ?? [] where !replaced.contains(item.id) {
            items += data.piece(item.range)
        }
        for field in TagField.allCases {
            guard let value = changes[field], !value.isEmpty else { continue }
            var body: Data
            if field == .track || field == .disc {
                let numbers = value.split(separator: "/").map { UInt16($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
                let first = numbers.first ?? 0
                let total = numbers.count > 1 ? numbers[1] : 0
                body = Data(count: 8) + Data([0, 0, UInt8(first >> 8), UInt8(first & 255), UInt8(total >> 8), UInt8(total & 255)])
                if field == .track { body += Data(count: 2) }
            } else {
                body = Data(big: 1) + Data(count: 4) + Data(value.utf8)
            }
            items += Self.atom(field.mp4, Self.atom("data", body))
        }
        var others = rest(meta, except: "ilst", skip: 4)
        if meta == nil {
            others = Self.atom("hdlr", Data(count: 8) + Data("mdirappl".utf8) + Data(count: 9))
        }
        let newMeta = Self.atom("meta", Data(count: 4) + others + Self.atom("ilst", items))
        let newUdta = Self.atom("udta", rest(udta, except: "meta") + newMeta)
        var body = rest(moov, except: "udta") + newUdta
        let shift = body.count + 8 - moov.range.count
        shiftOffsets(in: &body, by: shift, after: moov.range.upperBound)
        return [
            .old(0..<moov.range.lowerBound), .new(Self.atom("moov", body)), .old(moov.range.upperBound..<data.count),
        ]
    }
    private func shiftOffsets(in moov: inout Data, by shift: Int, after limit: Int) {
        func walk(_ range: Range<Int>, _ body: inout Data, depth: Int = 0) {
            guard depth < 8 else { return }
            for atom in atoms(range, in: body) {
                switch atom.id {
                case "trak", "mdia", "minf", "stbl": walk(atom.body, &body, depth: depth + 1)
                case "stco", "co64":
                    let wide = atom.id == "co64"
                    let start = atom.body.lowerBound + 8
                    for i in 0..<body.big(start - 4) {
                        let at = start + i * (wide ? 8 : 4)
                        guard at + (wide ? 8 : 4) <= atom.body.upperBound else { break }
                        let old = wide ? body.big(at) << 32 | body.big(at + 4) : body.big(at)
                        guard old >= limit, old <= data.count else { continue }
                        let new = old + shift
                        body.replaceSubrange(
                            at..<at + (wide ? 8 : 4), with: (wide ? Data(big: new >> 32) : Data()) + Data(big: new & 0xffff_ffff))
                    }
                default: break
                }
            }
        }
        walk(0..<moov.count, &moov)
    }
}

private struct Comments {
    var vendor = Data("winamp".utf8)
    var list: [(key: String, value: String)] = []
    init(_ source: Data) {
        let data = Data(source)
        guard data.count >= 8 else { return }
        let size = data.little(0)
        guard size + 8 <= data.count else { return }
        vendor = data.piece(4..<4 + size)
        var at = 8 + size
        for _ in 0..<data.little(4 + size) {
            guard at + 4 <= data.count else { break }
            let length = data.little(at)
            guard at + 4 + length <= data.count else { break }
            let text = String(decoding: data.piece(at + 4..<at + 4 + length), as: UTF8.self)
            let pair = text.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if pair.count == 2 { list.append((String(pair[0]), String(pair[1]))) }
            at += 4 + length
        }
    }
    func changed(_ changes: [TagField: String]) -> Data {
        let replaced = Set(changes.keys.flatMap(\.vorbis))
        var items = list.filter { !replaced.contains($0.key.uppercased()) }
        for field in TagField.allCases {
            if let value = changes[field], !value.isEmpty { items.append((field.vorbis[0], value)) }
        }
        var result = Data(little: vendor.count) + vendor + Data(little: items.count)
        for (key, value) in items {
            let bytes = Data((key + "=" + value).utf8)
            result += Data(little: bytes.count) + bytes
        }
        return result
    }
}

private struct ID3 {
    struct Frame {
        let id: String
        var flags: (UInt8, UInt8) = (0, 0)
        var body: Data
        var version = 3

        var content: Data {
            guard version == 4 else { return flags.1 & 0xc0 == 0 ? body : Data() }
            guard flags.1 & 0x0c == 0 else { return Data() }
            var bytes = flags.1 & 1 == 1 ? Data(body.dropFirst(4)) : body
            if flags.1 & 2 == 2 { bytes = ID3.resync(bytes) }
            return Data(bytes)
        }
        private static func decode(_ bytes: Data, _ encoding: UInt8) -> String {
            switch encoding {
            case 0: return String(data: bytes, encoding: .windowsCP1252) ?? ""
            case 3: return String(decoding: bytes, as: UTF8.self)
            default:
                let little = bytes.starts(with: [0xff, 0xfe])
                let marked = little || bytes.starts(with: [0xfe, 0xff])
                return String(
                    data: marked ? Data(bytes.dropFirst(2)) : bytes,
                    encoding: little ? .utf16LittleEndian : .utf16BigEndian) ?? ""
            }
        }
        private static func split(_ bytes: Data, _ encoding: UInt8, limit: Int = .max) -> [Data] {
            let bytes = Data(bytes)
            let wide = encoding == 1 || encoding == 2
            var result = [Data]()
            var start = 0
            var at = 0
            while at + (wide ? 1 : 0) < bytes.count, result.count + 1 < limit {
                if bytes[at] == 0 && (!wide || bytes[at + 1] == 0) {
                    result.append(Data(bytes[start..<at]))
                    start = at + (wide ? 2 : 1)
                    at = start
                } else {
                    at += wide ? 2 : 1
                }
            }
            result.append(Data(bytes[start...]))
            return result
        }
        var strings: [String] {
            let bytes = content
            guard let encoding = bytes.first else { return [] }
            return Self.split(Data(bytes.dropFirst()), encoding).map {
                Self.decode($0, encoding).trimmingCharacters(in: .controlCharacters)
            }
        }
        var comment: String? {
            let bytes = content
            guard bytes.count > 4 else { return nil }
            let parts = Self.split(Data(bytes.dropFirst(4)), bytes[0], limit: 2)
            guard parts.count == 2, Self.decode(parts[0], bytes[0]).isEmpty else { return nil }
            return Self.decode(parts[1], bytes[0]).trimmingCharacters(in: .controlCharacters)
        }
        private var pictureParts: (kind: UInt8, bytes: Data)? {
            let bytes = content
            guard bytes.count > 4, let end = bytes[1...].firstIndex(of: 0), end + 2 < bytes.count else { return nil }
            let parts = Self.split(Data(bytes[(end + 2)...]), bytes[0], limit: 2)
            return parts.count == 2 && !parts[1].isEmpty ? (bytes[end + 1], parts[1]) : nil
        }
        var picture: Data? { pictureParts?.bytes }
        var isCover: Bool { pictureParts?.kind == 3 }
    }
    var version = 3
    var frames: [Frame] = []

    init(_ source: Data) {
        let length = source.id3Length(at: 0)
        guard length > 10 else { return }
        let head = Data(source.piece(0..<10))
        version = Int(head[3])
        guard (2...4).contains(version) else {
            version = 3
            return
        }
        var bytes = Data(source.piece(10..<min(source.count, length)))
        if head[5] & 0x80 != 0 && version < 4 { bytes = Self.resync(bytes) }
        var at = 0
        if head[5] & 0x40 != 0 && version > 2 && bytes.count > 4 {
            at = version == 4 ? bytes.synchsafe(0) : bytes.big(0) + 4
        }
        let short = version == 2
        while at + (short ? 6 : 10) < bytes.count, bytes[at] != 0 {
            let id = String(decoding: bytes.piece(at..<at + (short ? 3 : 4)), as: UTF8.self)
            let size = short ? bytes.big(at + 2) & 0xffffff : version == 4 ? bytes.synchsafe(at + 4) : bytes.big(at + 4)
            let start = at + (short ? 6 : 10)
            guard size > 0, start + size <= bytes.count else { break }
            let body = Data(bytes.piece(start..<start + size))
            if short {
                if let frame = Self.widen(id, body) { frames.append(frame) }
            } else {
                frames.append(Frame(id: id, flags: (bytes[at + 8], bytes[at + 9]), body: body, version: version))
            }
            at = start + size
        }
        if short { version = 3 }
    }
    private static let wide = [
        "TT1": "TIT1", "TT2": "TIT2", "TT3": "TIT3", "TP1": "TPE1", "TP2": "TPE2", "TP3": "TPE3", "TP4": "TPE4",
        "TAL": "TALB", "TYE": "TYER", "TRK": "TRCK", "TPA": "TPOS", "TCO": "TCON", "COM": "COMM", "TCM": "TCOM",
        "TBP": "TBPM", "TCR": "TCOP", "TEN": "TENC", "TSS": "TSSE", "TPB": "TPUB", "TRC": "TSRC", "TXX": "TXXX",
        "ULT": "USLT", "CNT": "PCNT", "POP": "POPM", "TLA": "TLAN", "TLE": "TLEN", "WXX": "WXXX", "TKE": "TKEY",
    ]
    private static func widen(_ id: String, _ body: Data) -> Frame? {
        if id == "PIC", body.count > 5 {
            let type = String(decoding: body[1..<4], as: UTF8.self).uppercased() == "PNG" ? "image/png" : "image/jpeg"
            return Frame(id: "APIC", body: Data([body[0]]) + Data(type.utf8) + Data([0]) + body[4...])
        }
        return wide[id].map { Frame(id: $0, body: body) }
    }
    static func resync(_ bytes: Data) -> Data {
        var result = Data(capacity: bytes.count)
        var previous: UInt8 = 0
        for byte in bytes {
            if !(previous == 0xff && byte == 0) { result.append(byte) }
            previous = byte
        }
        return result
    }

    func changed(_ changes: [TagField: String]) throws -> Data {
        var kept = frames
        let ids = Set(changes.keys.map(\.id3.long))
        kept.removeAll {
            ids.contains($0.id) && ($0.id != "COMM" || $0.comment != nil)
                || changes[.year] != nil && ["TDRC", "TDAT", "TIME", "TRDA"].contains($0.id)
        }
        func encode(_ text: String) -> Data {
            if version == 4 { return Data([3]) + Data(text.utf8) }
            if text.allSatisfy(\.isASCII) { return Data([0]) + Data(text.utf8) }
            return Data([1, 0xff, 0xfe]) + (text.data(using: .utf16LittleEndian) ?? Data())
        }
        var made = [Frame]()
        for field in TagField.allCases {
            guard let value = changes[field], !value.isEmpty else { continue }
            let id = field == .year && version == 4 ? "TDRC" : field.id3.long
            var body = encode(value)
            if field == .comment {
                let text = body.dropFirst()
                let empty = body[0] == 1 ? Data([0xff, 0xfe, 0, 0]) : Data([0])
                body = Data([body[0]]) + Data("eng".utf8) + empty + text
            }
            made.append(Frame(id: id, body: body, version: version))
        }
        var content = Data()
        for frame in made + kept {
            content += Data(frame.id.utf8)
            content += version == 4 ? Data(synchsafe: frame.body.count) : Data(big: frame.body.count)
            content += Data([frame.flags.0, frame.flags.1]) + frame.body
        }
        content += Data(count: 512)
        guard content.count < 1 << 28 else { throw TagFailure("The details are too long for this file.") }
        return Data("ID3".utf8) + Data([UInt8(version), 0, 0]) + Data(synchsafe: content.count) + content
    }

    static func genre(_ text: String) -> String {
        if let match = text.firstMatch(of: /^\(?(\d{1,3})\)?/), let i = Int(match.1), genres.indices.contains(i),
            text.wholeMatch(of: /\(?\d{1,3}\)?.*/) != nil
        {
            let rest = text[match.range.upperBound...].trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? genres[i] : rest
        }
        return text
    }
    static let genres = """
        Blues,Classic Rock,Country,Dance,Disco,Funk,Grunge,Hip-Hop,Jazz,Metal,New Age,Oldies,Other,Pop,R&B,Rap,\
        Reggae,Rock,Techno,Industrial,Alternative,Ska,Death Metal,Pranks,Soundtrack,Euro-Techno,Ambient,Trip-Hop,\
        Vocal,Jazz+Funk,Fusion,Trance,Classical,Instrumental,Acid,House,Game,Sound Clip,Gospel,Noise,AlternRock,\
        Bass,Soul,Punk,Space,Meditative,Instrumental Pop,Instrumental Rock,Ethnic,Gothic,Darkwave,\
        Techno-Industrial,Electronic,Pop-Folk,Eurodance,Dream,Southern Rock,Comedy,Cult,Gangsta,Top 40,\
        Christian Rap,Pop/Funk,Jungle,Native American,Cabaret,New Wave,Psychadelic,Rave,Showtunes,Trailer,Lo-Fi,\
        Tribal,Acid Punk,Acid Jazz,Polka,Retro,Musical,Rock & Roll,Hard Rock,Folk,Folk-Rock,National Folk,Swing,\
        Fast Fusion,Bebob,Latin,Revival,Celtic,Bluegrass,Avantgarde,Gothic Rock,Progressive Rock,Psychedelic Rock,\
        Symphonic Rock,Slow Rock,Big Band,Chorus,Easy Listening,Acoustic,Humour,Speech,Chanson,Opera,\
        Chamber Music,Sonata,Symphony,Booty Bass,Primus,Porn Groove,Satire,Slow Jam,Club,Tango,Samba,Folklore,\
        Ballad,Power Ballad,Rhythmic Soul,Freestyle,Duet,Punk Rock,Drum Solo,Acapella,Euro-House,Dance Hall
        """.components(separatedBy: ",")
}

extension Data {
    fileprivate init(big value: Int) {
        self.init([UInt8(value >> 24 & 255), UInt8(value >> 16 & 255), UInt8(value >> 8 & 255), UInt8(value & 255)])
    }
    fileprivate init(little value: Int) { self.init(Data(big: value).reversed()) }
    fileprivate init(synchsafe value: Int) {
        self.init([21, 14, 7, 0].map { UInt8(value >> $0 & 127) })
    }
    fileprivate func piece(_ range: Range<Int>) -> Data {
        subdata(in: startIndex + range.lowerBound..<startIndex + Swift.max(range.lowerBound, range.upperBound))
    }
    fileprivate func big(_ at: Int) -> Int {
        guard at >= 0, at + 4 <= count else { return 0 }
        return (0..<4).reduce(0) { $0 << 8 | Int(self[startIndex + at + $1]) }
    }
    fileprivate func little(_ at: Int) -> Int {
        guard at >= 0, at + 4 <= count else { return 0 }
        return (0..<4).reduce(0) { $0 | Int(self[startIndex + at + $1]) << (8 * $1) }
    }
    fileprivate func synchsafe(_ at: Int) -> Int {
        guard at >= 0, at + 4 <= count else { return 0 }
        return (0..<4).reduce(0) { $0 << 7 | Int(self[startIndex + at + $1] & 127) }
    }
    fileprivate func word(_ at: Int) -> String {
        at + 4 <= count ? String(data: piece(at..<at + 4), encoding: .isoLatin1) ?? "" : ""
    }
    fileprivate func id3Length(at start: Int) -> Int {
        guard start + 10 <= count, word(start).hasPrefix("ID3") else { return 0 }
        let footer = self[startIndex + start + 5] & 0x10 != 0 ? 10 : 0
        return Swift.min(count, 10 + synchsafe(start + 6) + footer)
    }
}
