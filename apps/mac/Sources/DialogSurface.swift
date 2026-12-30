import AppKit

class DialogSurface: Surface {
    override var skinWindow: SkinWindow? { .dialog }
    let caption: String
    let primary: String
    let secondary: String?
    var initialFocus: NSView { self }
    private var grab: CGFloat = 0

    init(_ caption: String, size: NSSize, primary: String, secondary: String?) {
        self.caption = caption
        self.primary = primary
        self.secondary = secondary
        super.init(frame: R(origin: .zero, size: size))
        unregisterDraggedTypes()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func makeWindow() -> AmpWindow {
        let win = AmpWindow(caption, frame.size)
        let size = frame.size
        win.contentView = self
        win.resize(size)
        win.initialFirstResponder = initialFocus
        win.level = app.prefs.onTop ? .floating : .normal
        win.center()
        win.keepOnScreen()
        return win
    }
    @discardableResult func run() -> Bool {
        let win = makeWindow()
        win.makeKeyAndOrderFront(nil)
        defer { win.orderOut(nil) }
        return NSApp.runModal(for: win) == .OK
    }
    func show() -> AmpWindow {
        let win = makeWindow()
        win.makeKeyAndOrderFront(nil)
        return win
    }
    func showError() {
        app.main.beginSheet(makeWindow())
    }
    private func finish(_ response: NSApplication.ModalResponse) {
        guard let window else { return }
        if let parent = window.sheetParent {
            parent.endSheet(window, returnCode: response)
        } else if NSApp.modalWindow === window {
            NSApp.stopModal(withCode: response)
        } else {
            window.orderOut(nil)
        }
    }
    @objc func accept() { finish(.OK) }
    override func cancelOperation(_ sender: Any?) { finish(.cancel) }

    var scrollBar: LibraryScrollBar? { nil }
    var lineHeight: CGFloat { 1 }
    func scroll(to position: CGFloat) {}

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: accept()
        case 53: finish(.cancel)
        case 115: scroll(to: 0)
        case 119: scroll(to: scrollBar?.maximum ?? 0)
        case 116, 121, 125, 126:
            guard let bar = scrollBar else { return }
            let step = event.keyCode == 116 || event.keyCode == 121 ? bar.page : lineHeight
            scroll(to: bar.position + (event.keyCode == 116 || event.keyCode == 126 ? -step : step))
        default: super.keyDown(with: event)
        }
    }

    override func started(_ p: P, _ event: NSEvent) {
        guard let bar = scrollBar else { return }
        if pressed == "thumb" { grab = p.y - bar.thumb.minY }
        if pressed == "scroll" { scroll(to: bar.pageTarget(at: p.y)) }
    }
    override func dragged(_ p: P, _ event: NSEvent) {
        if pressed == "thumb", let bar = scrollBar { scroll(to: bar.dragTarget(at: p.y, grab: grab)) }
    }
    override func scrollWheel(with event: NSEvent) {
        guard let bar = scrollBar else { return }
        let delta = event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? 12 : 1)
        scroll(to: bar.position - delta.rounded(.awayFromZero) * lineHeight)
    }
    func paintContent() {}
    func linkTabs(_ fields: [NSView]) {
        for (field, next) in zip(fields, fields.dropFirst() + fields.prefix(1)) { field.nextKeyView = next }
    }
    func rowName(_ i: Int) -> String? { nil }
    override func paint() {
        paintCase("dialog", below: 20.5, controls: 57.5)
        titlebar(caption.uppercased(), "cancel")
        paintContent()
        scrollBar?.draw(in: self)
        let tray = R(5, h - Footer.height + 5, w - 9.5, 30)
        Hardware.linkTray.draw(tray, radius: 11)
        let key = R(tray.maxX - 97, tray.minY + 5, 91, 20.5)
        footerSocket("accept", primary, in: key)
        var lead = key.minX
        if let secondary {
            let cancel = key.offsetBy(dx: -96, dy: 0)
            footerSocket("secondary", secondary, in: cancel)
            lead = cancel.minX
        }
        paintFooterSpace(R(tray.minX + 6, key.minY, lead - tray.minX - 11, key.height))
    }
    func paintFooterSpace(_ space: R) {
        footerTrim(from: space.minX, to: space.maxX, midY: space.midY)
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        switch id {
        case "up", "down":
            if let bar = scrollBar { scroll(to: bar.position + (id == "down" ? lineHeight : -lineHeight)) }
        case "accept": accept()
        case "secondary": finish(.alertSecondButtonReturn)
        case "system", "cancel": finish(.cancel)
        default: break
        }
    }
    override func rightMouseDown(with event: NSEvent) {}
}
