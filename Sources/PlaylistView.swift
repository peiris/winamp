import AppKit

extension LibraryView {
    func paintQueueRows(_ table: R) {
        let font = NSFont(name: "ArialMT", size: 11) ?? .systemFont(ofSize: 11)
        let numberWidth = CGFloat(max(2, String(rows.count).count)) * 6 + 4
        let textX = left + numberWidth + 1
        let current = app.prefs.queue.index
        let limit = min(rows.count, offset + visibleCount)
        guard offset < limit else { return }
        for i in offset..<limit {
            let track = rows[i]
            let y = top + CGFloat(i - offset) * rowHeight
            let row = R(left, y, tableWidth, rowHeight)
            if selected.contains(i) { fill(row, .selectedFace) }
            if dragIndex == i { fill(R(left, y, tableWidth, 1.5), .white) }
            let ink = NSColor.rowInk(selected: selected.contains(i), playing: i == current)
            let number = String(i + 1) + "."
            func right(_ text: String, _ edge: CGFloat) -> CGFloat {
                let width = ceil((text as NSString).size(withAttributes: [.font: font]).width)
                let origin = max(left, edge - width)
                label(text, R(origin, y, width + 1, rowHeight), 11, ink, menuFont: font)
                return origin
            }
            _ = right(number, textX - 1)
            var end = table.maxX - 3
            if let time = track.duration ?? (i == current && app.duration > 0 ? app.duration : nil) {
                end = right(trackTime(time), end) - 6
            }
            let bounds = R(textX, y, end - textX, rowHeight)
            NSBezierPath(rect: bounds).clipped {
                label(
                    track.title, R(textX - horizontal, y, bounds.width + horizontal, rowHeight), 11, ink,
                    menuFont: font)
            }
            hit("row\(i)", row)
        }
    }

    func paintPlaylistButtons() {
        let footer = Footer(size, leftWidth: 162)
        footer.draw()
        footerBank(
            footer.left.insetBy(dx: 5, dy: 4),
            keys: [
                ("Add", "Add", 35), ("Rem", "Rem", 38), ("Sel", "Sel", 31), ("Misc", "Misc", 39),
            ])
        let actions = footer.actions.insetBy(dx: 5, dy: 4)
        let manage = R(actions.maxX - 94, actions.minY, 94, actions.height)
        let lcd = R(actions.minX, actions.minY, min(112, manage.minX - actions.minX - 3), actions.height)
        let total = rows.compactMap(\.duration).reduce(0, +)
        let duration = selectedTracks.compactMap(\.duration).reduce(0, +)
        let unknown = rows.contains { $0.duration == nil }
        footerDisplay(lcd, text: trackTime(duration) + "/" + trackTime(total) + (unknown ? "+" : ""))
        footerTrim(from: lcd.maxX, to: manage.minX, midY: lcd.midY)
        footerSocket("Manage", "Manage Playlist", in: manage)
    }
}
