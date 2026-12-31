import AVFoundation

struct SoundProblem: LocalizedError {
    let errorDescription: String?
}

/// Sound that macOS can't open as a file: other formats, tracker and game music, MIDI and streams.
protocol SoundSource: AnyObject {
    var rate: Double { get }
    var channels: Int { get }
    var duration: Double { get }
    var kbps: Int { get }
    var isLive: Bool { get }
    var isSeekable: Bool { get }
    func read(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ capacity: Int)
        -> (count: Int, time: Double)
    func seek(_ time: Double)
    func cancel()
}

final class MediaFile: SoundSource {
    let codec = codec_create()
    private(set) var info = CodecInfo()
    private(set) var isCancelled = false
    var rate: Double { info.rate }
    var channels: Int { Int(info.channels) }
    var duration: Double { info.duration.isFinite ? max(0, info.duration) : 0 }
    var kbps: Int { Int(info.kbps) }
    var isLive: Bool { info.live }
    var isSeekable: Bool { info.seekable }
    var hasPictures: Bool { info.pictures }

    func open(_ url: URL, pictures: Bool = false) throws {
        let address = url.isFileURL ? url.path : url.absoluteString
        var problem = [CChar](repeating: 0, count: 256)
        guard codec_open(codec, address, Int32(url.song ?? 0), pictures, &problem, 256) == 0 else {
            throw SoundProblem(errorDescription: String(cString: problem))
        }
        info = codec_info(codec)
        guard Deck.rates.contains(rate) else { throw CocoaError(.fileReadCorruptFile) }
    }
    deinit { codec_free(codec) }

    func read(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ capacity: Int)
        -> (count: Int, time: Double)
    {
        var time = 0.0
        return (Int(codec_read(codec, left, right, Int32(capacity), &time)), time)
    }
    func seek(_ time: Double) { _ = codec_seek(codec, time) }
    func cancel() {
        isCancelled = true
        codec_cancel(codec)
    }
    func tag(_ name: String) -> String? {
        var text = [CChar](repeating: 0, count: 1024)
        guard codec_tag(codec, name, &text, 1024) == 1 else { return nil }
        let bytes = Data(text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) })
        let line = Playlist.text(bytes).components(separatedBy: .controlCharacters).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? nil : line
    }
    var tags: Tags {
        var tags = Tags()
        for (field, name) in [
            (TagField.title, "title"), (.artist, "artist"), (.album, "album"), (.albumArtist, "album_artist"),
            (.year, "date"), (.track, "track"), (.disc, "disc"), (.genre, "genre"), (.comment, "comment"),
        ] { tags[field] = tag(name) ?? "" }
        return tags
    }
}

/// Plays MIDI with the instruments that come with macOS.
final class MidiFile: SoundSource {
    let rate = 44100.0, channels = 2, kbps = 0
    let isLive = false, isSeekable = true
    let duration: Double
    private let data: Data
    private var engine = AVAudioEngine()
    private var sequencer = AVAudioSequencer()
    private let block: AVAudioPCMBuffer

    init(_ url: URL) throws {
        guard url.isRegularFile, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 20_000_000
        else { throw CocoaError(.fileReadCorruptFile) }
        data = Self.song(in: try Data(contentsOf: url))
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        let score = AVAudioSequencer()
        try score.load(from: data)
        // Notes ring on after the last event.
        duration = (score.tracks.map(\.lengthInSeconds).filter(\.isFinite).max() ?? 0) + 1.5
        guard duration > 1.5, duration < 24 * 3600 else { throw CocoaError(.fileReadCorruptFile) }
        try begin()
    }
    // An .rmi file is a MIDI file inside a RIFF wrapper.
    private static func song(in data: Data) -> Data {
        guard data.prefix(4) == Data("RIFF".utf8), let start = data.range(of: Data("MThd".utf8)) else { return data }
        return data.subdata(in: start.lowerBound..<data.endIndex)
    }
    private func begin() throws {
        engine.stop()
        engine = AVAudioEngine()
        let synth = AVAudioUnitMIDIInstrument(
            audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_MusicDevice, componentSubType: kAudioUnitSubType_DLSSynth,
                componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        engine.attach(synth)
        engine.connect(synth, to: engine.mainMixerNode, format: nil)
        try engine.enableManualRenderingMode(.offline, format: block.format, maximumFrameCount: block.frameCapacity)
        sequencer = AVAudioSequencer(audioEngine: engine)
        try sequencer.load(from: data)
        for track in sequencer.tracks { track.destinationAudioUnit = synth }
        try engine.start()
        sequencer.prepareToPlay()
        try sequencer.start()
    }
    func read(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ capacity: Int)
        -> (count: Int, time: Double)
    {
        let time = Double(engine.manualRenderingSampleTime) / rate
        let count = min(capacity, 4096, Int((duration - time) * rate))
        guard count > 0, (try? engine.renderOffline(AVAudioFrameCount(count), to: block)) == .success,
            let audio = block.floatChannelData
        else { return (0, time) }
        left.update(from: audio[0], count: count)
        right.update(from: audio[1], count: count)
        return (count, time)
    }
    // Instruments and volumes are set by earlier events, so play up to the place instead of jumping there.
    func seek(_ time: Double) {
        if time < Double(engine.manualRenderingSampleTime) / rate { try? begin() }
        while true {
            let left = Int(time * rate) - Int(engine.manualRenderingSampleTime)
            guard left > 0,
                (try? engine.renderOffline(AVAudioFrameCount(min(left, 4096)), to: block)) == .success
            else { return }
        }
    }
    func cancel() {}
}

/// Keeps a few seconds of sound from a source scheduled on a player node.
final class SoundFeed {
    let source: SoundSource
    private let node: AVAudioPlayerNode
    private let format: AVAudioFormat
    private let end: Double?
    private let reading = DispatchQueue(label: "winamp.sound", qos: .userInitiated)
    // The node must not be stopped from its own completion handler.
    private let counting = DispatchQueue(label: "winamp.sound.count", qos: .userInitiated)
    private let lock = NSLock()
    private var ticket = 0
    private var scheduled: AVAudioFramePosition = 0
    private var left = 0
    private var marks = [(sample: AVAudioFramePosition, time: Double)]()
    private var wanted = false, running = false, ended = false, filling = false
    private var announced: String?
    private var touched = false
    var finished: (() -> Void)?
    var titled: ((String) -> Void)?
    var startAt: AVAudioTime?
    private static let block = 8192
    private var ahead: Int { Int(format.sampleRate * 3) }
    private var enough: Int { Int(format.sampleRate * (source.isLive ? 1.5 : 0.2)) }

    init(_ source: SoundSource, node: AVAudioPlayerNode, format: AVAudioFormat, end: Double?) {
        self.source = source
        self.node = node
        self.format = format
        self.end = end
    }

    func start(at time: Double?, playing: Bool) {
        lock.lock()
        ticket += 1
        let now = ticket
        reset()
        ended = false
        wanted = playing
        lock.unlock()
        reading.async { [self] in
            guard isCurrent(now) else { return }
            if let time, source.isSeekable, time > 0 || touched { source.seek(time) }
            touched = true
            fill(now)
        }
    }
    private func reset() {
        node.stop()
        scheduled = 0
        left = 0
        marks = []
        running = false
    }
    func play() {
        lock.lock()
        defer { lock.unlock() }
        wanted = true
        guard node.engine?.isRunning == true else { return }
        if running { node.play() } else { beginIfReady() }
    }
    func pause() {
        lock.lock()
        defer { lock.unlock() }
        wanted = false
        if running { node.pause() }
    }
    func stop() {
        source.cancel()
        lock.lock()
        defer { lock.unlock() }
        ticket += 1
        reset()
        wanted = false
    }
    func time(at sample: AVAudioFramePosition) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        guard running, let i = marks.lastIndex(where: { $0.sample <= sample }) else { return nil }
        if i > 200 { marks.removeFirst(i - 1) }
        let mark = marks[min(i, marks.count - 1)]
        guard mark.sample <= sample else { return nil }
        return mark.time + Double(sample - mark.sample) / format.sampleRate
    }

    private func isCurrent(_ now: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return ticket == now
    }
    private func beginIfReady() {
        guard wanted, !running, left > 0, ended || left >= enough, node.engine?.isRunning == true else { return }
        running = true
        node.play(at: startAt)
        startAt = nil
    }
    private func fill(_ now: Int) {
        while true {
            lock.lock()
            let more = ticket == now && !ended && left < ahead
            filling = more
            lock.unlock()
            guard more,
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Self.block)),
                let audio = buffer.floatChannelData
            else { return }
            let spare = UnsafeMutablePointer<Float>.allocate(capacity: format.channelCount == 1 ? Self.block : 1)
            defer { spare.deallocate() }
            var count = 0
            var time: Double?
            var over = false
            while count < Self.block / 2, !over {
                let right = format.channelCount == 1 ? spare : audio[1] + count
                let part = source.read(audio[0] + count, right, Self.block - count)
                guard part.count > 0 else {
                    over = true
                    break
                }
                time = time ?? part.time
                count += part.count
                if let end, let time, time + Double(count) / format.sampleRate >= end {
                    count = max(0, min(count, Int((end - time) * format.sampleRate)))
                    over = true
                }
            }
            announce(now)
            buffer.frameLength = AVAudioFrameCount(count)
            lock.lock()
            guard ticket == now else {
                lock.unlock()
                return
            }
            if over { ended = true }
            if count > 0 {
                marks.append((scheduled, time ?? 0))
                scheduled += AVAudioFramePosition(count)
                left += count
                node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                    self?.counting.async { self?.played(count, now) }
                }
            }
            beginIfReady()
            let done = ended && left == 0
            lock.unlock()
            if done { finish(now) }
        }
    }
    private func played(_ count: Int, _ now: Int) {
        lock.lock()
        guard ticket == now else {
            lock.unlock()
            return
        }
        left -= count
        let done = ended && left == 0
        // A slow connection ran dry. Start over with a full buffer, or the clock counts the silence.
        if left == 0, !ended { reset() }
        let refill = !ended && !filling && left < ahead
        if refill { filling = true }
        lock.unlock()
        if done { finish(now) }
        if refill { reading.async { [weak self] in self?.fill(now) } }
    }
    private func finish(_ now: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrent(now) else { return }
            self.finished?()
        }
    }
    private func announce(_ now: Int) {
        guard source.isLive, let title = (source as? MediaFile)?.tag("playing"), title != announced else { return }
        announced = title
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrent(now) else { return }
            self.titled?(title)
        }
    }
}

enum Sound {
    private static let foreign = Set(
        ["wma", "ape", "wv", "tta", "dts", "mka", "dsf", "dff"] + Playlist.modules + Playlist.games + Playlist.movies)

    static func source(for url: URL, pictures: Bool = false) throws -> SoundSource {
        if Playlist.midi.contains(url.pathExtension.lowercased()) { return try MidiFile(url.whole) }
        let media = MediaFile()
        try media.open(url, pictures: pictures)
        return media
    }
    /// macOS opens what it knows, and the decoders open the rest.
    static func open(_ url: URL, pictures: Bool = false) throws -> (file: AVAudioFile?, source: SoundSource?) {
        guard url.isRegularFile else { throw CocoaError(.fileReadUnknown) }
        let ext = url.pathExtension.lowercased()
        func native() -> AVAudioFile? {
            guard let file = try? AVAudioFile(forReading: url.whole), file.length > 0,
                Deck.rates.contains(file.processingFormat.sampleRate)
            else { return nil }
            return file
        }
        if !foreign.contains(ext), !Playlist.midi.contains(ext), let file = native() { return (file, nil) }
        do { return (nil, try source(for: url, pictures: pictures)) } catch {
            guard let file = native() else { throw error }
            return (file, nil)
        }
    }

    struct Details {
        var duration: Double, rate: Double
        var channels: Int
        var tags: Tags?
    }
    static func details(_ url: URL) -> Details? {
        guard let (file, source) = try? open(url) else { return nil }
        defer { source?.cancel() }
        let format = file?.processingFormat
        let rate = format?.sampleRate ?? source?.rate ?? 0
        guard rate >= 1 else { return nil }
        let whole = file.map { Double($0.length) / rate } ?? source?.duration ?? 0
        let duration = url.range.map { max(0, min($0.end ?? whole, whole) - $0.start) } ?? whole
        return Details(
            duration: duration, rate: rate, channels: format.map { Int($0.channelCount) } ?? source?.channels ?? 2,
            tags: (source as? MediaFile)?.tags)
    }

    /// Hands out the whole song in blocks.
    static func scan(_ url: URL, _ block: (AVAudioPCMBuffer) -> Bool) {
        guard let (file, source) = try? open(url) else { return }
        defer { source?.cancel() }
        let format =
            file?.processingFormat
            ?? AVAudioFormat(
                standardFormatWithSampleRate: source?.rate ?? 44100, channels: AVAudioChannelCount(source?.channels ?? 2))!
        let step = max(1, Int(format.sampleRate / 10)) * 50
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(step)) else { return }
        let start = url.range?.start ?? 0
        var left = url.range?.end.map { Int(($0 - start) * format.sampleRate) } ?? .max
        if let file { file.framePosition = min(file.length, AVAudioFramePosition(start * format.sampleRate)) }
        if start > 0 { source?.seek(start) }
        let spare = UnsafeMutablePointer<Float>.allocate(capacity: step)
        defer { spare.deallocate() }
        while left > 0 {
            if let file {
                guard file.framePosition < file.length,
                    (try? file.read(into: buffer, frameCount: AVAudioFrameCount(min(left, step)))) != nil
                else { return }
            } else if let source, let audio = buffer.floatChannelData {
                var count = 0
                while count < min(left, step) {
                    let right = format.channelCount == 1 ? spare : audio[1]
                    let part = source.read(audio[0] + count, right + count, min(left, step) - count).count
                    if part <= 0 { break }
                    count += part
                }
                buffer.frameLength = AVAudioFrameCount(count)
            }
            guard buffer.frameLength > 0, block(buffer) else { return }
            left -= Int(buffer.frameLength)
        }
    }
    /// The songs inside one game music file.
    static func songs(in url: URL) -> [Track] {
        guard Playlist.games.contains(url.pathExtension.lowercased()), url.isRegularFile else { return [Track(url)] }
        let media = MediaFile()
        guard (try? media.open(url)) != nil, media.info.songs > 1 else { return [Track(url)] }
        let name = url.deletingPathExtension().lastPathComponent
        return (1...min(256, Int(media.info.songs))).compactMap { number in
            url.part("song=\(number)").map { Track($0, title: "\(name) \(number)") }
        }
    }
}
