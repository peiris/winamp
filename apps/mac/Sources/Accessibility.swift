import AppKit

// AppKit cannot infer individual controls from a custom-drawn skin.
final class SkinControl: NSAccessibilityElement {
    weak var surface: Surface?
    let id: String
    var bounds = R.zero
    init(_ id: String, view: Surface) {
        self.id = id
        surface = view
        super.init()
        setAccessibilityParent(view)
        setAccessibilityRole(isSlider ? .slider : .button)
        setAccessibilityIdentifier(id)
    }
    var isSlider: Bool { ["volume", "seek", "balance"].contains(id) || id.hasPrefix("band") }
    override func accessibilityFrame() -> NSRect {
        guard let surface, let window = surface.window else { return .zero }
        return window.convertToScreen(surface.convert(bounds, to: nil))
    }
    override func accessibilityLabel() -> String? {
        if let dialog = surface as? DialogSurface {
            if id == "accept" { return dialog.primary }
            if id == "secondary" { return dialog.secondary }
            if id == "cancel" { return "Close" }
            if id.hasPrefix("entry:"), let i = Int(id.dropFirst(6)), let name = dialog.rowName(i) { return name }
        }
        if id.hasPrefix("button."), let label = surface?.skinLayout?.part(id)?.label { return label }
        if let hint = app.hint(id) { return hint }
        if let table = surface as? LibraryView, let i = table.suggestions.index(for: id) {
            return table.suggestions.items[i]
        }
        if let table = surface as? LibraryView, let i = table.additions.index(for: id) {
            return table.additions.items[i].title
        }
        if let table = surface as? LibraryView, id.hasPrefix("row"), let i = Int(id.dropFirst(3)),
            table.rows.indices.contains(i)
        {
            return table.rows[i].title
        }
        if id.hasPrefix("nav:"), let table = surface as? LibraryView { return table.name(of: String(id.dropFirst(4))) }
        if id.hasPrefix("pane"), let table = surface as? LibraryView, let i = Int(id.dropFirst(4).prefix(1)),
            let row = id.split(separator: ":").last.flatMap({ Int($0) }), table.groups[i].count >= row
        {
            return row == 0 ? "All" : table.groups[i][row - 1]
        }
        if id.hasPrefix("sort:"), let column = Column(rawValue: String(id.dropFirst(5))) { return column.name }
        if id.hasPrefix("rate:"), let stars = id.split(separator: ":").last { return stars == "1" ? "1 star" : "\(stars) stars" }
        if id.hasPrefix("queue:"), let i = Int(id.dropFirst(6)), app.prefs.queue.tracks.indices.contains(i) {
            return app.prefs.queue.tracks[i].title
        }
        if id.hasPrefix("tab"), let index = Int(id.suffix(1)) {
            return ["Equalizer", "Options", "Color Themes"][index]
        }
        if id.hasPrefix("theme"), let index = Int(id.dropFirst(5)), SkinTheme.all.indices.contains(index) {
            return SkinTheme.all[index].name
        }
        if id.hasPrefix("scale"), let index = Int(id.suffix(1)) {
            return "\(Settings.scalePercentages[index])%"
        }
        return id.split(separator: ":").last.map(String.init) ?? id
    }
    override func accessibilityValue() -> Any? {
        switch id {
        case "top": return app.prefs.onTop
        case "ticker": return app.prefs.scrollTitle
        case "hotkeys": return app.prefs.globalKeys
        case "time": return app.prefs.remaining
        case "normalVideo": return app.video.preferredSize == VideoView.normalSize
        case "doubleVideo": return app.video.preferredSize == VideoView.doubleSize
        default: break
        }
        if id.hasPrefix("scale"), let i = Int(id.dropFirst(5)), Settings.scales.indices.contains(i) {
            return app.prefs.scale == Settings.scales[i]
        }
        if id.hasPrefix("theme"), let i = Int(id.dropFirst(5)) { return app.player.themes.selection == i }
        if id == "volume" { return app.prefs.volume }
        if id == "seek" { return clockText(app.elapsed) }
        if id == "balance" { return app.prefs.balance }
        if id.hasPrefix("band"), let index = Int(id.dropFirst(4)) { return app.prefs.gains[index] }
        return nil
    }
    override func accessibilityPerformIncrement() -> Bool { adjust(1) }
    override func accessibilityPerformDecrement() -> Bool { adjust(-1) }
    private func adjust(_ step: Int) -> Bool {
        if id == "volume" {
            app.changeVolume(app.prefs.volume + step * 5)
        } else if id == "seek" {
            app.seek(app.elapsed + Double(step * 5))
        } else if id == "balance" {
            app.prefs.balance = max(-1, min(1, app.prefs.balance + Double(step) / 10))
            app.updateEQ()
        } else if id.hasPrefix("band"), let i = Int(id.dropFirst(4)) {
            app.prefs.gains[i] = min(12, max(-12, app.prefs.gains[i] + Double(step)))
            app.updateEQ(saveGains: true)
        } else {
            return false
        }
        return true
    }
    override func accessibilityPerformPress() -> Bool {
        guard let surface, !isSlider, let window = surface.window else { return false }
        if id.hasPrefix("menu:") {
            surface.showHeading(id)
        } else if let table = surface as? LibraryView, id.hasPrefix("row"), let i = Int(id.dropFirst(3)) {
            table.reveal(i)
            if table.showingResults {
                table.activateMusic(enqueue: false)
            } else {
                table.perform("playSelection")
            }
        } else if let event = NSEvent.mouseEvent(
            with: .leftMouseUp, location: surface.convert(P(x: bounds.midX, y: bounds.midY), to: nil),
            modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
            clickCount: 1, pressure: 0)
        {
            surface.activate(id, event)
            surface.needsDisplay = true
        }
        return true
    }
}
