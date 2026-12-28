import AppKit

final class PlayerField: NSTextField {
    override init(frame: R) {
        super.init(frame: frame)
        font = skinFont(.text, "ArialMT", 13)
        isBezeled = false
        isBordered = false
        focusRingType = .none
        drawsBackground = false
        textColor = .lcdInk
        // Single-line mode uses the standard bezel's baseline even on borderless
        // cells. Let the field scroll horizontally with the font's own metrics.
        cell?.wraps = false
        maximumNumberOfLines = 1
        cell?.isScrollable = true
        appearance = NSAppearance(named: .darkAqua)
    }
    override func textDidBeginEditing(_ notification: Notification) {
        super.textDidBeginEditing(notification)
        styleEditor()
    }
    func styleEditor() {
        guard let editor = currentEditor() as? NSTextView else { return }
        editor.insertionPointColor = .lcdInk
        editor.textColor = .lcdInk
        editor.selectedTextAttributes = [
            .foregroundColor: NSColor.rowInk(selected: true), .backgroundColor: NSColor.selectedFace,
        ]
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class PlayerDialog: DialogSurface {
    let fields: [PlayerField]
    private let labels: [String]
    private let body = NSScrollView()
    private let message: NSTextField
    private let panel: R
    private let hasScroll: Bool
    private let links: [(title: String, url: URL)]
    override var initialFocus: NSView { fields.first ?? self }

    init(
        _ caption: String, text: String = "", inputs: [(String, String)] = [], primary: String = "OK",
        secondary: String? = nil, links: [(title: String, url: URL)] = []
    ) {
        self.links = links
        message = NSTextField(wrappingLabelWithString: text)
        message.font = skinFont(.text, "ArialMT", 14.5)
        message.textColor = .rowInk(selected: false)
        message.isSelectable = true
        message.lineBreakMode = .byCharWrapping
        message.maximumNumberOfLines = 0
        let fieldHeight = CGFloat(inputs.count * 31)
        let available = (app.main.screen ?? NSScreen.main)?.visibleFrame.height ?? 740
        let limit = floor(min(360, max(84, floor(available / app.prefs.scale) - fieldHeight - 103)) / 17) * 17
        message.preferredMaxLayoutWidth = 468
        hasScroll = ceil(message.fittingSize.height) > limit
        if hasScroll { message.preferredMaxLayoutWidth -= LibraryScrollBar.width }
        let full = ceil(message.fittingSize.height)
        let height = text.isEmpty ? 0 : min(limit, full) + 14.5
        panel = R(9.5, 29, 485 - (hasScroll ? LibraryScrollBar.width : 0), height)
        message.frame = R(0, 0, panel.width - 17, full)
        labels = inputs.map { $0.0 }
        fields = inputs.enumerated().map { i, pair in
            let x: CGFloat = inputs.count > 1 ? 72 : 17
            let field = PlayerField(frame: R(x, 35 + height + CGFloat(i * 31), 487 - x, 15.5))
            field.placeholderAttributedString = NSAttributedString(
                string: pair.0, attributes: [.foregroundColor: NSColor.lcdInk.withAlphaComponent(0.8)])
            field.setAccessibilityLabel(pair.0)
            field.stringValue = pair.1
            return field
        }
        super.init(
            caption, size: NSSize(width: 504, height: 72 + height + fieldHeight), primary: primary,
            secondary: secondary)
        if !text.isEmpty {
            body.frame = panel.insetBy(dx: 8.5, dy: 7)
            body.drawsBackground = false
            body.automaticallyAdjustsContentInsets = false
            body.documentView = message
            body.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
                object: body.contentView)
            addSubview(body)
        }
        for field in fields {
            field.target = self
            field.action = #selector(accept)
            addSubview(field)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func scrolled() { needsDisplay = true }
    override var lineHeight: CGFloat { 17 }
    override var scrollBar: LibraryScrollBar? {
        guard hasScroll else { return nil }
        let page = body.contentView.bounds.height
        let maximum = message.frame.height - page
        guard maximum > 0.5 else { return nil }
        // NSClipView aligns its bounds to backing pixels. At fractional zoom a
        // fully scrolled document can still report a fraction of a point left.
        let y = body.contentView.bounds.minY
        let position = y < 1 ? 0 : (maximum - y < 1 ? maximum : y)
        return LibraryScrollBar(viewport: panel, page: page, maximum: maximum, position: position)
    }
    override func scroll(to position: CGFloat) {
        guard let bar = scrollBar else { return }
        body.contentView.scroll(to: P(x: 0, y: min(bar.maximum, max(0, position))))
        body.reflectScrolledClipView(body.contentView)
        needsDisplay = true
    }
    override func paintFooterSpace(_ space: R) {
        var x = space.minX
        for link in links {
            footerSocket("link:" + link.title, link.title, in: R(x, space.minY, 105.5, space.height))
            x += 92
        }
        footerTrim(from: x, to: space.maxX, midY: space.midY)
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if let link = links.first(where: { "link:" + $0.title == id }) {
            NSWorkspace.shared.open(link.url)
        } else {
            super.clicked(id, event)
        }
    }
    override func paintContent() {
        if panel.height > 0 {
            paintList(panel)
            outline(panel.insetBy(dx: -1, dy: -1), NSColor(0x191b20))
        }
        for (i, field) in fields.enumerated() {
            if fields.count > 1 {
                label(labels[i], R(14.5, field.frame.midY - 8.5, 50.5, 17), 12.5, .caseInk, bold: true)
            }
            LibrarySearch.drawGlass(field.frame.insetBy(dx: -7, dy: -5.5))
        }
    }
}
