import AppKit

final class Notifier {
    private final class Card: NSView {
        var track: Track?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func draw(_ dirtyRect: R) {
            guard let track else { return }
            LibrarySearch.drawGlass(bounds)
            paintArt(track, R(11, 11, 62, 62))
            let tags = app.catalog.tags(track)
            let width = bounds.width - 98
            label(tags[.title], R(84, 14, width, 20), 15, .lcdInk, bold: true)
            label(tags[.artist], R(84, 34, width, 18), 13, NSColor.lcdInk.withAlphaComponent(0.92))
            label(tags[.album], R(84, 51, width, 17), 12, NSColor.lcdInk.withAlphaComponent(0.72))
        }
        override func mouseDown(with event: NSEvent) {
            app.notifier.hide()
            NSApp.activate(ignoringOtherApps: true)
            if app.main.isMiniaturized { app.main.deminiaturize(nil) }
            app.main.makeKeyAndOrderFront(nil)
        }
    }
    private let card = Card(frame: R(0, 0, 330, 84))
    private var timer: Timer?
    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: card.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = card
        return panel
    }()

    func announce(_ track: Track) {
        guard app.prefs.quietSongs != true, !app.testing, !NSApp.isActive, app.fullscreen == nil,
            let area = (app.main.screen ?? NSScreen.main)?.visibleFrame
        else { return }
        card.track = track
        card.needsDisplay = true
        panel.setFrameOrigin(P(x: area.maxX - panel.frame.width - 16, y: area.minY + 16))
        panel.alphaValue = panel.isVisible ? panel.alphaValue : 0
        panel.orderFrontRegardless()
        fade(to: 1)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in self?.hide() }
    }
    func refresh() { if panel.isVisible { card.needsDisplay = true } }
    func hide() {
        timer?.invalidate()
        timer = nil
        fade(to: 0)
    }
    private func fade(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.25
            panel.animator().alphaValue = alpha
        } completionHandler: { [weak self] in
            guard let self, alpha == 0, self.timer == nil else { return }
            self.panel.orderOut(nil)
        }
    }
}
