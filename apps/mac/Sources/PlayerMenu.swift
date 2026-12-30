import AppKit

// The system menu bar and the skin use the same commands, enabled states and check marks.
final class MenuList: NSView, SkinHost {
    let drawings = SkinDrawings()
    static var face: NSFont { skinFont(.menu, "Tahoma", 13) }
    let items: [NSMenuItem]
    let rows: [R]
    private let columns: [(String, String)]
    let titleWidth: CGFloat
    let contentHeight: CGFloat
    var offset: CGFloat = 0
    var selected: Int? { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { !SkinTheme.current.hasArt(for: "menu") }

    private static func columns(_ item: NSMenuItem) -> (String, String) {
        let keys = [
            "open": "L", "url": "Ctrl+L", "jump": "J", "jumpTime": "Ctrl+J",
            "shuffle": "S", "mute": "M", "top": "Ctrl+A", "time": "Ctrl+T", "ml": "Alt+L", "pl": "Alt+E",
            "config": "Alt+G", "shade": "Ctrl+W", "info": "Alt+3", "bookmarkCurrent": "Ctrl+Alt+B",
            "previous": "Z", "play": "X", "pause": "C", "stop": "V", "next": "B", "save": "Ctrl+S",
            "search": "Ctrl+F", "close": "Ctrl+F4", "help": "F1", "about": "Ctrl+F1", "video": "Alt+V",
            "folder": "Shift+L", "after": "Ctrl+V", "back": "Left", "forward": "Right", "clear": "Ctrl+N",
            "addFolder": "Shift+L", "addURL": "Ctrl+L", "delete": "Del", "crop": "Ctrl+Del",
            "selectAll": "Ctrl+A",
            "invert": "Ctrl+I", "sortTitle": "Ctrl+Shift+1", "sortFile": "Ctrl+Shift+2",
            "sortPath": "Ctrl+Shift+3",
            "fullscreen": "Alt+Enter", "saveWeb": "Ctrl+Alt+G", "reverse": "Ctrl+R", "random": "Ctrl+Shift+R", "load": "Ctrl+O",
        ]
        let id = item.representedObject as? String ?? ""
        let title = item.title.replacingOccurrences(of: "…", with: "...")
        let shortcut = keys[id] ?? ""
        if !shortcut.isEmpty && title.hasSuffix("     " + shortcut) {
            return (String(title.dropLast(shortcut.count + 5)), shortcut)
        }
        return (title, shortcut)
    }

    init(menu: NSMenu, limit: NSSize) {
        items = menu.items
        let font = Self.face
        func width(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: font]).width) }
        columns = items.map(Self.columns)
        let style = SkinTheme.current.menu
        let longest = columns.map { width($0.0) }.max() ?? 0
        let keyWidth = columns.map { width($0.1) }.max() ?? 0
        let extra = 2 * (style.edge - 3.5) + style.text - 23
        let w = min(limit.width, max(style.width, min(408, longest) + 66 + keyWidth + extra))
        titleWidth = w - 56.5 - keyWidth - extra
        var y = style.edge
        rows = items.map { item in
            let height = item.isSeparatorItem ? style.separator : style.row
            defer { y += height }
            return R(style.edge, y, w - 2 * style.edge, height)
        }
        contentHeight = y + style.edge
        super.init(frame: R(0, 0, w, min(limit.height, contentHeight)))
        setAccessibilityElement(true)
        setAccessibilityRole(.menu)
        setAccessibilityLabel(menu.title)
    }
    required init?(coder: NSCoder) { fatalError() }

    static func command(_ item: NSMenuItem) -> String {
        let id = (item.representedObject as? String)?.prefix { $0 != ":" } ?? ""
        let name = SkinArt.alias(String(id))
        return name.isEmpty ? item.title.lowercased().filter { $0.isASCII && $0.isLetter } : name
    }
    func visibleRow(_ i: Int) -> R { rows[i].offsetBy(dx: 0, dy: -offset) }
    func index(at point: P) -> Int? {
        rows.indices.first {
            visibleRow($0).contains(point) && items[$0].isEnabled && !items[$0].isSeparatorItem
        }
    }
    func select(_ index: Int?) {
        selected = index
        guard let index else { return }
        let row = visibleRow(index)
        let edge = SkinTheme.current.menu.edge
        if row.minY < edge { offset = rows[index].minY - edge }
        if row.maxY > bounds.maxY - edge { offset = rows[index].maxY - bounds.maxY + edge }
    }
    func step(_ delta: Int) {
        guard !items.isEmpty else { return }
        var i = selected ?? (delta > 0 ? -1 : 0)
        for _ in items {
            i = (i + items.count + delta) % items.count
            if items[i].isEnabled && !items[i].isSeparatorItem {
                select(i)
                return
            }
        }
    }
    override func draw(_ dirtyRect: R) {
        let theme = SkinTheme.current
        let style = theme.menu
        drawings.begin(in: self, whole: dirtyRect.contains(bounds))
        defer { drawings.end() }
        if !isOpaque { NSGraphicsContext.current?.cgContext.clear(dirtyRect) }
        if theme.paint("menu", in: bounds, state: ["title": accessibilityLabel() ?? ""]) == .none {
            NSBezierPath(rect: bounds).metal([0xf4f6fa, 0xe1e4ec, 0xcbd2df], .menu)
            outline(bounds, NSColor(0x1f2430))
            let inner = bounds.insetBy(dx: 1, dy: 1)
            outline(inner, NSColor(0x828999))
            fill(R(1, 1, inner.width, 1), .shine(.menu))
            fill(R(1, 1, 1, inner.height), .shine(.menu))
        }
        NSGraphicsContext.saveGraphicsState()
        bounds.insetBy(dx: style.edge, dy: style.edge).clip()
        for (i, item) in items.enumerated() {
            let r = visibleRow(i)
            if !r.intersects(bounds) { continue }
            if item.isSeparatorItem {
                let y = r.midY - 1.75
                if theme.paint("menuLine", in: R(r.minX + 2.5, y, r.width - 5, 3.5)) != .none { continue }
                fill(R(r.minX + 2.5, y + 1, r.width - 5, 1), NSColor(0x9095a1))
                fill(R(r.minX + 2.5, y + 2.5, r.width - 5, 1), .shine(.menu))
                continue
            }
            let active = selected == i
            let ink: NSColor =
                !item.isEnabled
                ? NSColor.menuInk.withAlphaComponent(0.48) : active ? .rowInk(selected: true) : .menuInk
            let (title, key) = columns[i]
            let command = Self.command(item)
            let checked = item.state == .on
            let face = theme.paint(
                "menuRow", in: r, on: checked, hot: active, off: !item.isEnabled, ink: ink,
                state: [
                    "text": title, "shortcut": key, "command": command, "submenu": item.submenu != nil, "index": i,
                ])
            if face == .own { continue }
            if active, theme.paint("menuItem", in: r, hot: true) == .none, face == .none { fill(r, .selectedFace) }
            let mark = R(r.minX + 3.5, r.midY - 6, 12, 12)
            if !checked {
                theme.paint("menuIcon", command, in: mark, hot: active, off: !item.isEnabled, ink: ink)
            }
            label(
                title,
                R(r.minX + style.text, r.minY, key.isEmpty ? r.width - style.text - 19 : titleWidth, r.height), 13,
                ink, menuFont: Self.face)
            if !key.isEmpty {
                let font = Self.face
                let width = ceil((key as NSString).size(withAttributes: [.font: font]).width)
                label(key, R(r.maxX - width - 17, r.minY, width + 2.5, r.height), 13, ink, menuFont: Self.face)
            }
            if item.submenu != nil,
                theme.paint("menuArrow", in: R(r.maxX - 15.5, r.midY - 6, 12, 12), hot: active, ink: ink) == .none
            {
                triangle(P(x: r.maxX - 9.5, y: r.midY), width: 5, height: 8.5, direction: P(x: 1, y: 0), ink: ink)
            }
            if checked, theme.paint("menuCheck", in: mark, hot: active, ink: ink) == .none {
                checkMark(mark, ink: ink)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}

// Borderless, opaque panels keep menus outside the player's bounds without changing key window.
final class PlayerMenu {
    weak var owner: Surface?
    private(set) var lists: [MenuList] = []
    private var panels: [NSWindow] = []
    private var pending: Timer?
    private var trackingPress = false
    private var heading: String?
    private var scale: CGFloat = 1
    var isOpen: Bool { !lists.isEmpty }

    func close() {
        remove(from: 0)
        owner?.hover = ""
        owner?.openHeading = nil
        owner = nil
        heading = nil
        trackingPress = false
    }
    private func remove(from level: Int) {
        pending?.invalidate()
        pending = nil
        while panels.count > level {
            panels.removeLast().orderOut(nil)
            lists.removeLast()
        }
    }
    private func append(_ menu: NSMenu, at anchor: P, parent: R? = nil) {
        guard let win = owner?.window else { return }
        let screen =
            NSScreen.screens.first(where: { $0.frame.contains(anchor) }) ?? win.screen ?? NSScreen.main
        let limit = (screen?.visibleFrame ?? win.frame).insetBy(dx: 2, dy: 2)
        let view = MenuList(
            menu: menu, limit: NSSize(width: floor(limit.width / scale), height: floor(limit.height / scale)))
        let size = view.frame.size
        var rect = R(anchor.x, anchor.y - size.height * scale, size.width * scale, size.height * scale)
        if rect.maxX > limit.maxX, let parent { rect.origin.x = parent.minX - rect.width + 2 }
        rect.origin.x = max(limit.minX, min(rect.minX, limit.maxX - rect.width))
        rect.origin.y = max(limit.minY, min(rect.minY, limit.maxY - rect.height))
        let panel = NSWindow(
            contentRect: rect.integral, styleMask: .borderless, backing: .buffered, defer: false)
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = view.isOpaque
        if !view.isOpaque { panel.backgroundColor = .clear }
        panel.level = .popUpMenu
        panel.acceptsMouseMovedEvents = true
        panel.contentView = view
        view.bounds = R(0, 0, view.frame.width / scale, view.frame.height / scale)
        lists.append(view)
        panels.append(panel)
        app.playSound("menu")
        panel.orderFront(nil)
    }
    func open(_ name: String, in surface: Surface, at p: P, bar: Bool = false) {
        close()
        guard let win = surface.window else { return }
        owner = surface
        scale = (win as? AmpWindow)?.zoomFactor ?? 1
        heading = bar ? "menu:" + name : nil
        surface.openHeading = heading
        surface.pressed = ""
        append(app.menu(name), at: win.convertPoint(toScreen: surface.convert(p, to: nil)))
    }
    func showChild(_ depth: Int, _ i: Int) {
        let list = lists[depth]
        guard let sub = list.items[i].submenu else { return }
        remove(from: depth + 1)
        list.select(i)
        let row = panels[depth].convertToScreen(list.convert(list.visibleRow(i), to: nil))
        append(sub, at: P(x: row.maxX + 1, y: row.maxY + 3 * scale), parent: panels[depth].frame)
    }
    private func activate(_ depth: Int, _ i: Int) {
        let item = lists[depth].items[i]
        if item.submenu != nil {
            showChild(depth, i)
            lists.last?.step(1)
        } else if let id = item.representedObject as? String, item.isEnabled {
            let source = owner
            close()
            app.action(id, from: source)
        }
    }
    private func switchHeading(_ delta: Int) {
        guard let owner, let heading else { return }
        let bars = owner.hits.filter { $0.0.hasPrefix("menu:") }
        guard let current = bars.firstIndex(where: { $0.0 == heading }) else { return }
        owner.showHeading(bars[(current + bars.count + delta) % bars.count].0)
        lists.last?.step(1)
    }
    func key(_ event: NSEvent) -> Bool {
        guard let list = lists.last else { return false }
        let depth = lists.count - 1
        pending?.invalidate()
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            close()
            return false
        }
        switch event.keyCode {
        case 53, 123:
            if depth > 0 {
                remove(from: depth)
            } else if event.keyCode == 123 && heading != nil {
                switchHeading(-1)
            } else {
                close()
            }
        case 124:
            if let i = list.selected, list.items[i].submenu != nil {
                activate(depth, i)
            } else {
                switchHeading(1)
            }
        case 125, 126: list.step(event.keyCode == 125 ? 1 : -1)
        case 36, 76, 49:
            if let i = list.selected { activate(depth, i) }
        default:
            if let c = event.charactersIgnoringModifiers?.lowercased(), !c.isEmpty {
                let matches = list.items.indices.filter {
                    list.items[$0].isEnabled && list.items[$0].title.lowercased().hasPrefix(c)
                }
                if let first = matches.first {
                    let i = matches.first { $0 > (list.selected ?? -1) } ?? first
                    list.select(i)
                    if matches.count == 1 { activate(depth, i) }
                }
            }
        }
        return true
    }

    func mouse(_ event: NSEvent) -> Bool {
        guard isOpen, let owner, let win = owner.window else { return false }
        let p = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        let down = event.type == .leftMouseDown || event.type == .rightMouseDown
        let up = event.type == .leftMouseUp || event.type == .rightMouseUp
        if down || event.type == .leftMouseDragged { trackingPress = true }
        defer { if up { trackingPress = false } }
        if let depth = panels.lastIndex(where: { $0.frame.contains(p) }) {
            let list = lists[depth]
            let local = list.convert(panels[depth].convertPoint(fromScreen: p), from: nil)
            if event.type == .scrollWheel {
                remove(from: depth + 1)
                let delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 21.5)
                list.offset = max(0, min(list.contentHeight - list.bounds.height, round(list.offset - delta)))
                list.selected = nil
                return true
            }
            let index = list.index(at: local)
            if up && trackingPress, let index {
                activate(depth, index)
                return true
            }
            if index != list.selected {
                if index == nil && lists.count > depth + 1 { return true }
                remove(from: depth + 1)
                list.selected = index
                if let index, list.items[index].submenu != nil {
                    pending = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in
                        self?.showChild(depth, index)
                    }
                }
            }
            return true
        }
        if heading != nil {
            let id = owner.target(owner.convert(win.convertPoint(fromScreen: p), from: nil))
            if id.hasPrefix("menu:") {
                if id != heading { owner.showHeading(id) } else if down { close() }
                return true
            }
        }
        if down || (up && trackingPress) { close() }
        return true
    }
}
