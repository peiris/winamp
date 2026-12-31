import AVFoundation
import AppKit

final class VideoView: Surface {
    static let normalSize = NSSize(width: 614, height: 378)
    static let doubleSize = NSSize(width: 1162, height: 692)
    static let leastSize = NSSize(width: 586, height: 369)
    let movie = AVPlayerLayer()
    private var preview: CGFloat?
    private var travel: ClosedRange<CGFloat> = 0...1
    override var skinWindow: SkinWindow? { .video }
    var screenRect: R {
        skinLayout.map { $0.part("screen")?.frame ?? .zero }
            ?? R(7, 26.5, max(1, w - 14.5), max(1, h - 26.5 - Footer.height))
    }
    var footerRect: R { skinLayout != nil ? .zero : R(0, h - Footer.height, w, Footer.height) }

    private var picture: AVPlayer?
    var pictures: AVPlayerItem? { picture?.currentItem }
    private var seeking = false
    private(set) var film: Movie?
    private var screen: AVSampleBufferDisplayLayer?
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

    func show(_ film: Movie) {
        guard let layer else { return }
        self.film = film
        screen = film.addScreen(to: layer)
        needsLayout = true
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
        film?.stop()
        film = nil
        screen = nil
    }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        movie.frame = screenRect
        if let screen { film?.place(screen, in: screenRect) }
        CATransaction.commit()
    }
    private var isChannel: Bool { film == nil && app.source == nil && app.usingHLS }
    var isYouTube: Bool { film == nil && !isChannel }
    override func paint() {
        paintCase("video", below: 20.5, controls: 57.5)
        titlebar(isYouTube ? "VIDEO • YOUTUBE" : isChannel ? "INTERNET TV" : "VIDEO", "video")
        Hardware.searchBezel.draw(screenRect.insetBy(dx: -2.5, dy: -2.5), as: "socket", radius: 5)
        ornament("screen", in: screenRect) { fill(screenRect, .black) }
        paintFooter()
        grip(R(w - 21.5, h - 21.5, 20.5, 20.5))
        hit("resize", R(w - 20.5, h - 20.5, 20.5, 20.5))
    }

    private func paintFooter() {
        let footer = Footer(size)
        footer.draw()
        let key = footer.leadingKey(width: 67)
        let paused = app.status == .paused
        footerSocket(paused ? "play" : "pause", paused ? "Play" : "Pause", in: key)
        let elapsed = preview.map { $0 * app.duration } ?? app.elapsed
        let remaining = app.prefs.remaining && app.duration > 0
        let display = footer.display(after: key.width)
        footerDisplay(display, text: remaining ? "-" + trackTime(app.duration - elapsed) : trackTime(elapsed))
        hit("time", display)

        let actions = footer.actions.insetBy(dx: 6, dy: 5)
        let sizes = R(actions.minX, actions.minY, 140, actions.height)
        Hardware.linkSocket.draw(sizes, radius: 6.5)
        let face = sizes.insetBy(dx: 2.05, dy: 2.05)
        let half = (face.width - 2) / 3
        footerKey(
            "normalVideo", "1×", in: R(face.minX, face.minY, half, face.height),
            active: (window as? AmpWindow)?.preferredSize == Self.normalSize)
        footerKey(
            "doubleVideo", "2×", in: R(face.minX + half + 1, face.minY, half, face.height),
            active: (window as? AmpWindow)?.preferredSize == Self.doubleSize)
        footerKey("fullscreen", "Full", in: R(face.maxX - half, face.minY, half, face.height))
        var end = actions.maxX
        if isYouTube {
            let external = R(actions.maxX - 128.5, actions.minY, 128.5, actions.height)
            footerSocket("external", "Open on YouTube", in: external)
            end = external.minX
        }

        let rail = R(sizes.maxX + 8.5, key.midY - 3.5, end - sizes.maxX - 17, 7)
        guard rail.width >= 34 else { return }
        travel = (rail.minX + 11)...(rail.maxX - 11)
        if app.duration > 0 {
            let x =
                travel.lowerBound + (preview ?? app.player.seekFraction)
                * (travel.upperBound - travel.lowerBound)
            groove(rail, "seek", fillTo: x)
            thumb(R(x - 11, key.midY - 5.5, 21.5, 11), "seek", down: pressed == "seek")
            hit("seek", rail.insetBy(dx: 0, dy: -8.5))
        } else {
            Hardware.trim.draw(rail)
        }
    }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, screenRect.contains(point(event)) {
            app.toggleFullscreen()
        } else {
            super.mouseDown(with: event)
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
        super.resizeWindow(max(Self.leastSize.width, width), max(Self.leastSize.height, height))
    }
}
