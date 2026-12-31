import AVFoundation
import AppKit

/// Shows the pictures of a file or stream in step with the deck that plays its sound.
final class Movie {
    let media: MediaFile
    private weak var deck: Deck?
    private let decoding = DispatchQueue(label: "winamp.movie", qos: .userInitiated)
    private let lock = NSLock()
    private var waiting = [(picture: CVPixelBuffer, time: Double, serial: Int32)]()
    private var stopped = false
    private var late = false
    private var screens = [AVSampleBufferDisplayLayer]()
    private(set) var latest: CVPixelBuffer?
    private var timer: Timer?
    private(set) var shown = 0

    init?(_ deck: Deck) {
        guard let media = deck.media, media.hasPictures else { return nil }
        self.media = media
        self.deck = deck
        codec_show(media.codec, true)
        decoding.async { self.decode() }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.present() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    func stop() {
        timer?.invalidate()
        timer = nil
        lock.lock()
        stopped = true
        waiting = []
        lock.unlock()
        codec_show(media.codec, false)
        for screen in screens { screen.removeFromSuperlayer() }
        screens = []
    }
    func addScreen(to host: CALayer, below other: CALayer? = nil) -> AVSampleBufferDisplayLayer {
        let screen = AVSampleBufferDisplayLayer()
        screen.backgroundColor = .black
        screen.videoGravity = .resizeAspect
        if let other { host.insertSublayer(screen, below: other) } else { host.addSublayer(screen) }
        screens.append(screen)
        if let latest { show(latest, on: screen) }
        return screen
    }
    func remove(_ screen: AVSampleBufferDisplayLayer) {
        screen.removeFromSuperlayer()
        screens.removeAll { $0 === screen }
    }
    // Phones record sideways and note how to turn the picture.
    func place(_ screen: CALayer, in frame: R) {
        let turned = media.info.rotation % 180 != 0
        screen.setAffineTransform(.identity)
        screen.bounds = R(0, 0, turned ? frame.height : frame.width, turned ? frame.width : frame.height)
        screen.position = P(x: frame.midX, y: frame.midY)
        let flipped = screen.superlayer?.contentsAreFlipped() == true
        screen.setAffineTransform(
            CGAffineTransform(rotationAngle: (flipped ? 1 : -1) * CGFloat(media.info.rotation) * .pi / 180))
    }

    private func decode() {
        while true {
            lock.lock()
            let (over, full, hurry) = (stopped || media.isCancelled, waiting.count >= 6, late)
            lock.unlock()
            if over { return }
            if full {
                Thread.sleep(forTimeInterval: 0.01)
                continue
            }
            var picture: Unmanaged<CVPixelBuffer>?
            var time = 0.0
            var serial: Int32 = 0
            let result = codec_picture(media.codec, hurry, &picture, &time, &serial)
            guard result == 1, let picture = picture?.takeRetainedValue() else {
                Thread.sleep(forTimeInterval: result == 0 ? 0.01 : 0.05)
                continue
            }
            lock.lock()
            waiting.append((picture, time, serial))
            lock.unlock()
        }
    }
    private func present() {
        guard let deck else { return }
        let clock = deck.heard + deck.start
        let serial = codec_serial(media.codec)
        lock.lock()
        waiting.removeAll { $0.serial != serial }
        let due = waiting.lastIndex { $0.time <= clock + 0.008 }
        let picture = due.map { waiting[$0].picture } ?? (latest == nil ? waiting.first?.picture : nil)
        late = due.map { clock - waiting[$0].time > 0.4 } ?? false
        if let due { waiting.removeFirst(due + 1) }
        lock.unlock()
        guard let picture else { return }
        latest = picture
        shown += 1
        for screen in screens { show(picture, on: screen) }
    }
    private func show(_ picture: CVPixelBuffer, on screen: AVSampleBufferDisplayLayer) {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: nil, imageBuffer: picture, formatDescriptionOut: &format)
        guard let format else { return }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: picture, formatDescription: format, sampleTiming: &timing,
            sampleBufferOut: &sample)
        guard let sample,
            let notes = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary]
        else { return }
        notes.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
        let renderer = screen.sampleBufferRenderer
        if renderer.status == .failed { renderer.flush() }
        renderer.enqueue(sample)
    }
}
