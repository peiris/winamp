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
    lazy var kbps = Int(
        Double((try? file.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) * 0.008 / duration)
    var duration: Double { Double(file.length) / rate }
    var elapsed: Double {
        if let stamp = node.lastRenderTime, let t = node.playerTime(forNodeTime: stamp) {
            position = offset + Double(t.sampleTime) / t.sampleRate
        }
        return position
    }
    var finished: (() -> Void)?
    var interrupted: (() -> Void)?
    static let frequencies: [Float] = [70, 180, 320, 600, 1000, 3000, 6000, 12000, 14000, 16000]

    init(_ url: URL) throws {
        file = try AVAudioFile(forReading: url)
        rate = file.processingFormat.sampleRate
        guard file.length > 0, rate > 0 else { throw CocoaError(.fileReadCorruptFile) }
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
        equalizer.installTap(onBus: 0, bufferSize: 2048, format: nil) { [samples] buffer, _ in
            guard buffer.format.commonFormat == .pcmFormatFloat32 else { return }
            samples.push(
                buffer.mutableAudioBufferList, frames: Int(buffer.frameLength), rate: buffer.format.sampleRate
            )
        }
        // AVAudioEngine stops itself when the output device or its format changes.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.interrupted?() }
        }
        try engine.start()
    }
    func restart() throws {
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
        try engine.start()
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
    }
}
