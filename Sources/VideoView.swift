import AVFoundation
import AppKit

final class VideoView: Surface {
    static let normalSize = NSSize(width: 512, height: 315)
    static let doubleSize = NSSize(width: 968, height: 577)
    let movie = AVPlayerLayer()
    private var preview: CGFloat?
    private var travel: ClosedRange<CGFloat> = 0...1
    override var skinWindow: SkinWindow? { .video }
    var screenRect: R {
        skinLayout.map { $0.part("screen")?.frame ?? .zero }
            ?? R(6, 22, max(1, w - 12), max(1, h - 22 - Footer.height))
    }
    var footerRect: R { skinLayout != nil ? .zero : R(0, h - Footer.height, w, Footer.height) }

    private var picture: AVPlayer?
    private var seeking = false
    override init(frame: R) {
        super.init(frame: frame)
        wantsLayer = true
        movie.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(movie)
    }
    required init?(coder: NSCoder) { fatalError() }
    // YouTube's video mix can deliver silent buffers to an audio tap. Keep
    // the existing AAC player, its EQ and its clock running uninterrupted.
    func followAudio(from url: URL, at time: Double) {
        let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPUserAgentKey: YouTubeMusic.agent])
        let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.isMuted = true
        picture = player
        movie.player = player
        player.seek(
            to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func synchronize(to audio: AVPlayer) {
        guard let picture else { return }
        if picture.currentItem?.status == .failed || picture.status == .failed {
            app.hideVideo()
            app.flash("Video unavailable")
            return
        }
        let playing = audio.timeControlStatus == .playing
        if !playing && picture.rate != 0 { picture.pause() }
        guard picture.currentItem?.status == .readyToPlay, !seeking else { return }
        if playing && picture.rate == 0 { picture.play() }
        guard picture.timeControlStatus != .waitingToPlayAtSpecifiedRate else { return }
        let time = audio.currentTime()
        let drift = time.seconds - picture.currentTime().seconds
        if abs(drift) > (playing ? 0.25 : 0.04) {
            seeking = true
            picture.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                DispatchQueue.main.async { self?.seeking = false }
            }
        } else if playing {
            // Recover small decoder delays without skipping video frames or changing audio.
            let rate: Float = drift > 0.025 ? 1.05 : drift < -0.025 ? 0.95 : 1
            if picture.rate != rate { picture.rate = rate }
        }
    }

    func detach() {
        picture?.pause()
        picture?.replaceCurrentItem(with: nil)
        picture = nil
        movie.player = nil
    }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        movie.frame = screenRect
        CATransaction.commit()
    }
    override func paint() {
        paintCase("video", below: 17, controls: 48)
        titlebar("VIDEO • YOUTUBE", "video")
        Hardware.searchBezel.draw(screenRect.insetBy(dx: -2, dy: -2), as: "socket", radius: 4)
        fill(screenRect, .black)
        paintFooter()
        grip(R(w - 18, h - 18, 17, 17))
        hit("resize", R(w - 17, h - 17, 17, 17))
    }

    private func paintFooter() {
        let footer = Footer(size)
        footer.draw()
        let key = footer.leadingKey(width: 56)
        let paused = app.status == .paused
        footerSocket(paused ? "play" : "pause", paused ? "Play" : "Pause", in: key)
        let elapsed = preview.map { $0 * app.duration } ?? app.elapsed
        let remaining = app.prefs.remaining && app.duration > 0
        let display = footer.display(after: key.width)
        footerDisplay(display, text: remaining ? "-" + trackTime(app.duration - elapsed) : trackTime(elapsed))
        hit("time", display)

        let actions = footer.actions.insetBy(dx: 5, dy: 4)
        let sizes = R(actions.minX, actions.minY, 78, actions.height)
        Hardware.linkSocket.draw(sizes, radius: 5.5)
        let face = sizes.insetBy(dx: 1.7, dy: 1.7)
        let half = (face.width - 1) / 2
        footerKey(
            "normalVideo", "1×", in: R(face.minX, face.minY, half, face.height),
            active: (window as? AmpWindow)?.preferredSize == Self.normalSize)
        footerKey(
            "doubleVideo", "2×", in: R(face.midX + 0.5, face.minY, half, face.height),
            active: (window as? AmpWindow)?.preferredSize == Self.doubleSize)
        let external = R(actions.maxX - 107, actions.minY, 107, actions.height)
        footerSocket("external", "Open on YouTube", in: external)

        let rail = R(sizes.maxX + 7, key.midY - 3, external.minX - sizes.maxX - 14, 6)
        guard rail.width >= 28 else { return }
        travel = (rail.minX + 9)...(rail.maxX - 9)
        if app.duration > 0 {
            let x =
                travel.lowerBound + (preview ?? app.player.seekFraction)
                * (travel.upperBound - travel.lowerBound)
            groove(rail, "seek", fillTo: x)
            thumb(R(x - 9, key.midY - 4.5, 18, 9), "seek", down: pressed == "seek")
            hit("seek", rail.insetBy(dx: 0, dy: -7))
        } else {
            Hardware.trim.draw(rail)
        }
    }
    override func dragged(_ p: P, _ event: NSEvent) {
        guard pressed == "seek", app.duration > 0 else { return }
        preview = min(1, max(0, (p.x - travel.lowerBound) / (travel.upperBound - travel.lowerBound)))
    }
    override func mouseUp(with event: NSEvent) {
        if let preview {
            self.preview = nil
            app.seek(preview * app.duration)
        }
        super.mouseUp(with: event)
    }
    override func resizeWindow(_ width: CGFloat, _ height: CGFloat) {
        super.resizeWindow(max(488, width), max(307, height))
    }
}
