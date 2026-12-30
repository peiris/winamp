import AVFoundation

// One deck per song allows adjacent local tracks to overlap during a crossfade.
final class Deck {
    let engine = AVAudioEngine()
    let node = AVAudioPlayerNode()
    let equalizer = AVAudioUnitEQ(numberOfBands: 10)
    let file: AVAudioFile?
    let rate: Double
    let channels: Int
    // Where the song begins and ends in a file that holds several.
    let start: Double
    private let end: Double
    private let feed: SoundFeed?
    var media: MediaFile? { feed?.source as? MediaFile }
    var isLive: Bool { feed?.source.isLive == true }
    var isSeekable: Bool { feed?.source.isSeekable ?? true }
    private var offset = 0.0
    private var position = 0.0
    private var observer: NSObjectProtocol?
    var serial = 0
    let samples = SampleWindow()
    private var latency = 0.0
    lazy var kbps: Int = {
        guard let file else { return feed?.source.kbps ?? 0 }
        let size = (try? file.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return Int(Double(size) * 0.008 * rate / Double(file.length))
    }()
    var duration: Double { isLive ? 0 : max(0, end - start) }
    var elapsed: Double {
        if let stamp = node.lastRenderTime, let t = node.playerTime(forNodeTime: stamp) {
            if let feed {
                position = feed.time(at: t.sampleTime).map { max(0, $0 - start) } ?? position
            } else {
                position = offset + Double(t.sampleTime) / t.sampleRate
            }
        }
        return position
    }
    // The moment now leaving the speakers, smooth between render cycles.
    var heard: Double {
        guard node.isPlaying, let stamp = node.lastRenderTime, stamp.isHostTimeValid else { return elapsed }
        let ahead = AVAudioTime.seconds(forHostTime: stamp.hostTime) + latency - CACurrentMediaTime()
        return elapsed - min(1, max(-0.1, ahead))
    }
    var finished: (() -> Void)?
    var interrupted: (() -> Void)?
    var titled: ((String) -> Void)? {
        get { feed?.titled }
        set { feed?.titled = newValue }
    }
    static let rates = 1000.0...1_000_000
    static let frequencies: [Float] = [70, 180, 320, 600, 1000, 3000, 6000, 12000, 14000, 16000]

    private static let observe: AURenderCallback = { info, flags, time, _, frames, buffers in
        guard flags.pointee.contains(.unitRenderAction_PostRender), let buffers else { return noErr }
        let deck = Unmanaged<Deck>.fromOpaque(info).takeUnretainedValue()
        deck.samples.push(
            buffers, frames: Int(frames), rate: deck.rate, start: time.pointee.mSampleTime / deck.rate,
            heard: AVAudioTime.seconds(forHostTime: time.pointee.mHostTime) + deck.latency)
        return noErr
    }

    convenience init(_ url: URL, pictures: Bool = false) throws {
        let (file, source) = try Sound.open(url, pictures: pictures)
        try self.init(file, source, range: url.range)
    }
    init(_ file: AVAudioFile?, _ source: SoundSource?, range: (start: Double, end: Double?)? = nil) throws {
        guard let rate = file?.processingFormat.sampleRate ?? source?.rate, Self.rates.contains(rate),
            let format = file?.processingFormat
                ?? AVAudioFormat(
                    standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(source?.channels ?? 2))
        else { throw CocoaError(.fileReadCorruptFile) }
        self.file = file
        self.rate = rate
        channels = Int(format.channelCount)
        let whole = file.map { Double($0.length) / rate } ?? source?.duration ?? 0
        start = range?.start ?? 0
        end = min(whole, range?.end ?? whole)
        guard source?.isLive == true || end == 0 || start < end else { throw CocoaError(.fileReadCorruptFile) }
        let node = node
        feed = source.map { SoundFeed($0, node: node, format: format, end: range?.end) }
        engine.attach(node)
        engine.attach(equalizer)
        engine.connect(node, to: equalizer, format: format)
        engine.connect(equalizer, to: engine.mainMixerNode, format: format)
        for (i, band) in equalizer.bands.enumerated() {
            band.filterType = .parametric
            band.frequency = min(Self.frequencies[i], Float(rate) * 0.48)
            band.bandwidth = 1
            band.bypass = false
        }
        // installTap delivers 100 ms blocks after they are heard, too late for a display.
        AudioUnitAddRenderNotify(equalizer.audioUnit, Self.observe, Unmanaged.passUnretained(self).toOpaque())
        // AVAudioEngine stops itself when the output device or its format changes.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.interrupted?() }
        }
        feed?.finished = { [weak self] in self?.finished?() }
        try engine.start()
        latency = engine.outputNode.presentationLatency
    }
    func restart() throws {
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
        try engine.start()
        latency = engine.outputNode.presentationLatency
    }
    func configure(_ prefs: Settings, level: Double = 0) {
        equalizer.globalGain = Float((prefs.eq ? prefs.gains[0] : 0) + level)
        for (i, band) in equalizer.bands.enumerated() {
            band.bypass = !prefs.eq
            band.gain = Float(prefs.gains[i + 1])
        }
        engine.mainMixerNode.pan = Float(prefs.balance)
    }
    func seek(_ position: Double, playing: Bool) {
        serial += 1
        let ticket = serial
        samples.clear()
        if let feed {
            self.position = position
            feed.start(at: feed.source.isSeekable ? start + position : nil, playing: playing)
            return
        }
        guard let file else { return }
        node.stop()
        let last = min(file.length, AVAudioFramePosition(end * rate))
        let frame = max(0, min(last - 1, AVAudioFramePosition((start + position) * rate)))
        offset = Double(frame) / rate - start
        self.position = offset
        node.scheduleSegment(
            file, startingFrame: frame, frameCount: AVAudioFrameCount(clamping: last - frame), at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async { if self?.serial == ticket { self?.finished?() } }
        }
        if playing { node.play() }
    }
    func play() { if let feed { feed.play() } else { node.play() } }
    func pause() { if let feed { feed.pause() } else { node.pause() } }
    func stop() {
        serial += 1
        feed?.stop()
        node.stop()
        engine.stop()
    }
    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        stop()
        AudioUnitRemoveRenderNotify(equalizer.audioUnit, Self.observe, Unmanaged.passUnretained(self).toOpaque())
    }
}
