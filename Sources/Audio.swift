import AVFoundation

// One deck per file allows adjacent local tracks to overlap during a crossfade.
final class Deck {
    let engine = AVAudioEngine()
    let node = AVAudioPlayerNode()
    let equalizer = AVAudioUnitEQ(numberOfBands: 10)
    let file: AVAudioFile
    let rate: Double
    private var offset = 0.0
    private var position = 0.0
    private var observer: NSObjectProtocol?
    var serial = 0
    let samples = SampleWindow()
    private var latency = 0.0
    lazy var kbps = Int(
        Double((try? file.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) * 0.008 / duration)
    var duration: Double { Double(file.length) / rate }
    var elapsed: Double {
        if let stamp = node.lastRenderTime, let t = node.playerTime(forNodeTime: stamp) {
            position = offset + Double(t.sampleTime) / t.sampleRate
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

    init(_ url: URL) throws {
        guard url.isRegularFile else { throw CocoaError(.fileReadUnknown) }
        file = try AVAudioFile(forReading: url)
        rate = file.processingFormat.sampleRate
        guard file.length > 0, Self.rates.contains(rate) else { throw CocoaError(.fileReadCorruptFile) }
        engine.attach(node)
        engine.attach(equalizer)
        engine.connect(node, to: equalizer, format: file.processingFormat)
        engine.connect(equalizer, to: engine.mainMixerNode, format: file.processingFormat)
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
        node.stop()
        samples.clear()
        let frame = max(0, min(file.length - 1, AVAudioFramePosition(position * rate)))
        offset = Double(frame) / rate
        self.position = offset
        node.scheduleSegment(
            file, startingFrame: frame, frameCount: AVAudioFrameCount(clamping: file.length - frame), at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async { if self?.serial == ticket { self?.finished?() } }
        }
        if playing { node.play() }
    }
    func stop() {
        serial += 1
        node.stop()
        engine.stop()
    }
    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        stop()
        AudioUnitRemoveRenderNotify(equalizer.audioUnit, Self.observe, Unmanaged.passUnretained(self).toOpaque())
    }
}
