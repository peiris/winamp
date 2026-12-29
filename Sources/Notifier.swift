import AppKit

final class Notifier {
    final class Card: Surface {
        static let standard = NSSize(width: 330, height: 84)
        var track: Track?
        override var skinWindow: SkinWindow? { .notification }
        override func paint() {
            guard let track else { return }
            hit("drag", content)
            if SkinTheme.current.paint("window", "notification", in: content, colors: [.display, .digits], track: track)
                == .none
            { LibrarySearch.drawGlass(content) }
            paintArt(track, R(11, 11, 62, 62))
            let tags = app.catalog.tags(track)
            let width = w - 98
            label(tags[.title], R(84, 14, width, 20), 15, .lcdInk, bold: true, as: "title")
            label(tags[.artist], R(84, 34, width, 18), 13, NSColor.lcdInk.withAlphaComponent(0.92), as: "artist")
            label(tags[.album], R(84, 51, width, 17), 12, NSColor.lcdInk.withAlphaComponent(0.72), as: "album")
        }
        override func mouseDown(with event: NSEvent) {
            if ["drag", "", "resize"].contains(target(point(event))) {
                pressed = "drag"
            } else {
                super.mouseDown(with: event)
            }
        }
        override func mouseDragged(with event: NSEvent) {}
        override func mouseUp(with event: NSEvent) {
            guard pressed == "drag" else {
                super.mouseUp(with: event)
                return
            }
            pressed = ""
            app.notifier.hide()
            NSApp.activate(ignoringOtherApps: true)
            if app.main.isMiniaturized { app.main.deminiaturize(nil) }
            app.main.makeKeyAndOrderFront(nil)
        }
        override func rightMouseDown(with event: NSEvent) { app.notifier.hide() }
        func fit() -> NSSize {
            let size = skinPlan?.size ?? Self.standard
            let edges = skinMargins
            let whole = NSSize(
                width: size.width + edges.left + edges.right, height: size.height + edges.top + edges.bottom)
            margins = edges
            setFrameSize(whole)
            bounds = R(-edges.left, -edges.top, whole.width, whole.height)
            return whole
        }
    }
    let card = Card(frame: R(origin: .zero, size: Card.standard))
    private var timer: Timer?
    private var place = R.zero, away = R.zero
    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: card.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = card
        return panel
    }()

    func announce(_ track: Track) {
        guard app.prefs.quietSongs != true, !app.testing, !NSApp.isActive, app.fullscreen == nil,
            let area = (app.main.screen ?? NSScreen.main)?.visibleFrame
        else { return }
        card.track = track
        let plan = card.skinPlan
        let size = card.fit()
        let corner = plan?.corner ?? ["bottom", "right"]
        let x: CGFloat
        switch corner[1] {
        case "left": x = area.minX + 16
        case "center": x = area.midX - size.width / 2
        default: x = area.maxX - size.width - 16
        }
        let y = corner[0] == "top" ? area.maxY - size.height - 16 : area.minY + 16
        place = R(x.rounded(), y.rounded(), size.width, size.height)
        away = place
        if plan?.slides == true {
            switch corner[1] {
            case "left": away.origin.x = area.minX - size.width
            case "center": away.origin.y = corner[0] == "top" ? area.maxY : area.minY - size.height
            default: away.origin.x = area.maxX
            }
        }
        panel.setFrame(panel.isVisible ? place : away, display: false)
        _ = card.fit()
        card.needsDisplay = true
        panel.invalidateShadow()
        panel.alphaValue = panel.isVisible ? panel.alphaValue : 0
        panel.orderFrontRegardless()
        app.script?.fire("notification")
        fade(to: 1)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: plan?.seconds ?? 4, repeats: false) { [weak self] _ in self?.hide() }
    }
    func refresh() { if panel.isVisible { card.needsDisplay = true } }
    func hide() {
        timer?.invalidate()
        timer = nil
        fade(to: 0)
    }
    private func fade(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup {
            $0.duration = place == away ? 0.25 : 0.4
            $0.timingFunction = CAMediaTimingFunction(name: alpha == 0 ? .easeIn : .easeOut)
            panel.animator().alphaValue = alpha
            if place != away { panel.animator().setFrame(alpha == 0 ? away : place, display: true) }
        } completionHandler: { [weak self] in
            guard let self, alpha == 0, self.timer == nil else { return }
            self.panel.orderOut(nil)
        }
    }
}
