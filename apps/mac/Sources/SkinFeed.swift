import AVFoundation
import AppKit
import Metal
import VideoToolbox

func drawPicture(_ image: CGImage, in r: R, radius: CGFloat = 0) {
    guard r.width > 0, r.height > 0 else { return }
    let size = NSSize(width: image.width, height: image.height)
    let zoom = min(size.width / r.width, size.height / r.height)
    let part = NSSize(width: r.width * zoom, height: r.height * zoom)
    rounded(r, min(max(0, radius), min(r.width, r.height) / 2)).clipped {
        NSImage(cgImage: image, size: size).draw(
            in: r, from: R((size.width - part.width) / 2, (size.height - part.height) / 2, part.width, part.height),
            operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
}

/// The pictures of the playing video for skins that show them inside their own windows.
final class VideoFeed {
    private var wanted = -10.0
    private var image: CGImage?
    private var song: String?
    private var follower: AVPlayer?
    private var isSeeking = false
    private var film: Movie?
    private var shown: CVPixelBuffer?
    private var output: (item: AVPlayerItem, video: AVPlayerItemVideoOutput)?
    private var lookup: Task<Void, Never>?
    private var found: (song: String, source: YouTubeMusic.PlaybackSource)?

    private static let sample: CGImage? = {
        let picture = NSImage(size: NSSize(width: 640, height: 360), flipped: false) { r in
            NSGradient(colors: [NSColor(srgb: 0x1b2a6b), NSColor(srgb: 0xd2487a), NSColor(srgb: 0xffc46b)])?.draw(in: r, angle: 60)
            NSColor.white.withAlphaComponent(0.85).setFill()
            polygon([P(x: 285, y: 130), P(x: 285, y: 230), P(x: 370, y: 180)]).fill()
            return true
        }
        return picture.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }()

    // The source of a saved YouTube video is only known after asking for it.
    var hasPictures: Bool {
        if SkinPreview.isRequested { return true }
        guard app.status != .stopped, let track = app.current else { return false }
        if app.deck?.media?.hasPictures == true { return true }
        return app.showsPictures(app.source ?? (found?.song == track.location ? found?.source : nil))
    }
    func picture() -> CGImage? {
        if SkinPreview.isRequested { return Self.sample }
        wanted = CACurrentMediaTime()
        return song == app.current?.location && hasPictures ? image : nil
    }
    func release() {
        lookup?.cancel()
        lookup = nil
        detach()
        follower?.pause()
        follower?.replaceCurrentItem(with: nil)
        follower = nil
        isSeeking = false
        film?.stop()
        film = nil
        shown = nil
    }
    private func detach() {
        if let output { output.item.remove(output.video) }
        output = nil
    }

    func tick() {
        guard !app.testing else { return }
        guard CACurrentMediaTime() - wanted < 1, app.status != .stopped, let track = app.current else {
            if song != nil { release() }
            song = nil
            image = nil
            return
        }
        if song != track.location {
            release()
            image = nil
            song = track.location
        }
        let window = app.video.contentView as? VideoView
        if let deck = app.deck, deck.media?.hasPictures == true {
            if window?.film == nil, film == nil { film = Movie(deck) }
            take((window?.film ?? film)?.latest)
            return
        }
        if app.usingHLS, let item = app.stream?.currentItem {
            guard app.showsPictures(app.source) else { return }
            read(item)
            return
        }
        guard let source = app.source ?? (found?.song == track.location ? found?.source : nil) else {
            if app.deck != nil, track.video != false { find(track) }
            return
        }
        guard app.showsPictures(source), let hls = source.hls else { return }
        if let item = window?.pictures {
            read(item)
            return
        }
        if follower == nil {
            let item = AVPlayerItem(asset: AVURLAsset(url: hls, options: [AVURLAssetHTTPUserAgentKey: YouTubeMusic.agent]))
            item.preferredMaximumResolution = CGSize(width: 1280, height: 720)
            follower = AVPlayer(playerItem: item)
            follower?.isMuted = true
        }
        guard let follower, let item = follower.currentItem, item.status == .readyToPlay else { return }
        follow(follower)
        read(item)
    }
    private func find(_ track: Track) {
        guard lookup == nil, let id = track.youtube?.video else { return }
        lookup = Task { @MainActor [weak self] in
            let source = try? await app.music.source(id)
            guard let self, !Task.isCancelled, let source else { return }
            found = (track.location, source)
        }
    }
    private func follow(_ player: AVPlayer) {
        let isPlaying = app.status == .playing
        if !isPlaying, player.rate != 0 { player.pause() }
        if isPlaying, player.rate == 0 { player.play() }
        guard !isSeeking, player.timeControlStatus != .waitingToPlayAtSpecifiedRate else { return }
        let drift = app.elapsed - player.currentTime().seconds
        guard abs(drift) > (isPlaying ? 0.3 : 0.05) else { return }
        isSeeking = true
        player.seek(
            to: CMTime(seconds: app.elapsed, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero
        ) { [weak self] _ in DispatchQueue.main.async { self?.isSeeking = false } }
    }
    private func read(_ item: AVPlayerItem) {
        if output?.item !== item {
            detach()
            let video = AVPlayerItemVideoOutput(pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            item.add(video)
            output = (item, video)
        }
        guard let video = output?.video else { return }
        let time = video.itemTime(forHostTime: CACurrentMediaTime())
        guard video.hasNewPixelBuffer(forItemTime: time) else { return }
        take(video.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil))
    }
    private func take(_ buffer: CVPixelBuffer?) {
        guard let buffer, buffer !== shown else { return }
        shown = buffer
        var fresh: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &fresh)
        if let fresh { image = fresh }
    }
}

/// Runs a skin's own visualizers inside its windows, away from the visualizer window.
final class VisualFeed {
    private final class Show {
        let stage = SkinStage()
        var targets: [MTLTexture] = []
        var moment = SkinShader.Moment()
        var last = 0.0
        var wanted = 0.0
        var isBusy = false
        var average: Float = 0.3
        var image: CGImage?
    }
    private var shows = [String: Show]()
    private lazy var commands = SkinShader.device?.makeCommandQueue()
    var isRunning: Bool { !shows.isEmpty }

    func tick() {
        let now = CACurrentMediaTime()
        shows = shows.filter { now - $0.value.wanted < 2 }
    }
    func picture(_ name: String?, _ size: NSSize) -> CGImage? {
        let all = SkinTheme.current.visualizers
        guard let visual = all.first(where: { $0.name == name }) ?? all.first else { return nil }
        let matrix = NSGraphicsContext.current?.cgContext.deviceMatrix ?? .identity
        let wide = min(1600, max(16, (size.width * hypot(matrix.a, matrix.b)).rounded()))
        let tall = min(1600, max(16, (size.height * hypot(matrix.c, matrix.d)).rounded()))
        if SkinPreview.isRequested { return try? SkinShader.still(visual, NSSize(width: wide, height: tall)) }
        guard !app.testing else { return nil }
        let key = "\(visual.name) \(size)"
        let show = shows[key] ?? Show()
        let now = CACurrentMediaTime()
        show.wanted = now
        guard shows[key] != nil || shows.count < 6 else { return nil }
        shows[key] = show
        if !show.isBusy, now - show.last > 0.02 { draw(visual, show, Int(wide), Int(tall), now) }
        return show.image
    }
    private func draw(_ visual: SkinVisualizer, _ show: Show, _ width: Int, _ height: Int, _ now: Double) {
        guard let commands, case .success(let shader) = SkinShader.load(visual), !shader.isBroken,
            show.stage.prepare(visual, width, height, commands)
        else { return }
        if show.targets.first?.width != width || show.targets.first?.height != height {
            let plan = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            plan.usage = [.renderTarget, .shaderRead]
            plan.storageMode = commands.device.hasUnifiedMemory ? .shared : .managed
            show.targets = [commands.device.makeTexture(descriptor: plan)].compactMap { $0 }
        }
        guard let target = show.targets.first, let buffer = commands.makeCommandBuffer() else { return }
        let step = Float(min(0.05, max(0.001, now - show.last)))
        show.last = now
        show.moment.time += step
        show.moment.step = step
        show.moment.bass = Float(app.skinValue("bass"))
        show.moment.mid = Float(app.skinValue("mid"))
        show.moment.treble = Float(app.skinValue("treble"))
        show.average += (show.moment.bass - show.average) * min(1, step * 1.5)
        show.moment.beat = max(0, show.moment.beat - step * 3)
        if show.moment.bass > show.average * 1.12 + 0.02, show.moment.beat < 0.3 { show.moment.beat = 1 }
        show.stage.listen(step)
        shader.encode(buffer, visual, show.moment, show.stage, to: target)
        if target.storageMode == .managed, let copy = buffer.makeBlitCommandEncoder() {
            copy.synchronize(resource: target)
            copy.endEncoding()
        }
        show.isBusy = true
        buffer.addCompletedHandler { [weak show] buffer in
            let isLost = buffer.error != nil
            let image = isLost ? nil : Self.image(target)
            DispatchQueue.main.async {
                if isLost { shader.fail() }
                show?.image = image ?? show?.image
                show?.isBusy = false
            }
        }
        buffer.commit()
    }
    private static func image(_ texture: MTLTexture) -> CGImage? {
        let row = texture.width * 4
        var bytes = [UInt8](repeating: 0, count: row * texture.height)
        texture.getBytes(
            &bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        guard let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),
            provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
