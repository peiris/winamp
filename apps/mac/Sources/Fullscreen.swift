import AVFoundation
import AppKit

final class FullscreenWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    private let canvas = NSView()
    private let caption = CATextLayer()
    private let shade = CALayer()
    private var movie: AVPlayerLayer?
    private weak var film: Movie?
    private var screenLayer: AVSampleBufferDisplayLayer?
    private var visual: MilkdropView?
    private(set) var preset: (any PresetView)?
    private var idle: Timer?
    private var follower: Timer?

    init(on screen: NSScreen, movie player: AVPlayer?, film: Movie?) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        backgroundColor = .black
        level = .mainMenu + 1
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        acceptsMouseMovedEvents = true
        contentView = canvas
        canvas.wantsLayer = true
        if let film, let host = canvas.layer {
            show(film, in: host)
            follower = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.follow() }
        } else if let player {
            let layer = AVPlayerLayer(player: player)
            layer.frame = canvas.bounds
            layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            canvas.layer?.addSublayer(layer)
            movie = layer
            follower = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.follow() }
        } else if let view = app.makePresetView(canvas.bounds) {
            view.autoresizingMask = [.width, .height]
            canvas.addSubview(view)
            preset = view
        } else {
            let view = MilkdropView(frame: canvas.bounds)
            view.autoresizingMask = [.width, .height]
            canvas.addSubview(view)
            visual = view
        }
        shade.frame = R(0, 0, screen.frame.width, 96)
        shade.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
        shade.zPosition = 10
        caption.frame = R(40, 26, screen.frame.width - 80, 44)
        caption.fontSize = 26
        caption.contentsScale = screen.backingScaleFactor
        caption.foregroundColor = .white
        caption.truncationMode = .end
        shade.addSublayer(caption)
        canvas.layer?.addSublayer(shade)
        shade.opacity = 0
    }
    private func show(_ film: Movie, in host: CALayer) {
        let layer = film.addScreen(to: host)
        film.place(layer, in: canvas.bounds)
        self.film = film
        screenLayer = layer
    }
    private func follow() {
        guard let source = app.video.contentView as? VideoView else {
            if app.status != .loading { app.leaveFullscreen() }
            return
        }
        if let next = source.film, next !== film, let host = canvas.layer {
            movie?.player = nil
            show(next, in: host)
        }
        if let player = source.movie.player, player !== movie?.player { movie?.player = player }
    }
    func appear() {
        NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        makeKeyAndOrderFront(nil)
        makeFirstResponder(self)
        showCaption()
    }
    override func close() {
        idle?.invalidate()
        follower?.invalidate()
        NSCursor.setHiddenUntilMouseMoves(false)
        NSApp.presentationOptions = []
        movie?.player = nil
        if let screenLayer { film?.remove(screenLayer) }
        super.close()
    }
    func showCaption(_ text: String? = nil) {
        let time = trackTime(app.elapsed) + (app.duration > 0 ? " / " + trackTime(app.duration) : "")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        caption.string = text ?? (app.nowPlaying.map { $0 + "     " + time } ?? "")
        CATransaction.commit()
        shade.opacity = 1
        idle?.invalidate()
        idle = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: false) { [weak self] _ in
            self?.shade.opacity = 0
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }
    func choose(_ scene: Int, announce: Bool) {
        visual?.choose(scene)
        if announce { showCaption(MilkdropScene.all[scene].name) }
    }
    override func mouseMoved(with event: NSEvent) { if shade.opacity == 0 { showCaption() } }
    override func mouseDown(with event: NSEvent) { if event.clickCount == 2 { app.leaveFullscreen() } }
    override func scrollWheel(with event: NSEvent) {
        guard event.scrollingDeltaY != 0 else { return }
        app.changeVolume(app.prefs.volume + (event.scrollingDeltaY > 0 ? 2 : -2))
        showCaption("Volume: \(app.prefs.volume)%")
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 || Shortcuts.chord(event) == "Alt+Return" {
            app.leaveFullscreen()
        } else if event.charactersIgnoringModifiers?.lowercased() == "n", visual != nil {
            app.action("nextScene")
        } else if app.key(event) {
            showCaption()
        }
    }
    override func resignKey() {
        super.resignKey()
        app.leaveFullscreen()
    }
}

extension App {
    func toggleFullscreen() {
        guard fullscreen == nil else {
            leaveFullscreen()
            return
        }
        guard let screen = (video.isVisible ? video : main).screen ?? NSScreen.main else { return }
        let view = video.contentView as? VideoView
        let player = view?.movie.player
        guard player != nil || view?.film != nil || MilkdropView.isAvailable else {
            flash("Fullscreen isn’t available on this Mac")
            return
        }
        let window = FullscreenWindow(on: screen, movie: player, film: view?.film)
        fullscreen = window
        window.appear()
    }
    func leaveFullscreen() {
        guard let window = fullscreen else { return }
        fullscreen = nil
        window.close()
        (video.isVisible ? video : main).makeKeyAndOrderFront(nil)
    }
    func chooseScene(_ scene: Int, announce: Bool = true) {
        let scene = scene % MilkdropScene.all.count
        prefs.scene = scene
        self.scope.milkdrop?.choose(scene)
        fullscreen?.choose(scene, announce: announce)
        if announce { flash(MilkdropScene.all[scene].name) }
    }
}
