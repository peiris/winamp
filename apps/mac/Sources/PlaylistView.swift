import AppKit

extension LibraryView {
    func paintQueueRows(_ table: R) {
        let font = skinFont(.list, "ArialMT", 13)
        let numberWidth = CGFloat(max(2, String(rows.count).count)) * 7 + 5
        let textX = left + numberWidth + 1
        let current = app.prefs.queue.index
        let limit = min(rows.count, offset + visibleCount)
        guard offset < limit else { return }
        for i in offset..<limit {
            let track = rows[i]
            let y = top + CGFloat(i - offset) * rowHeight
            let row = R(left, y, tableWidth, rowHeight)
            hit("row\(i)", row)
            let done = paintSong(
                .playlist, row,
                SkinRow(
                    index: i, track: track, selected: selected.contains(i), playing: i == current,
                    hovered: isHovering("row\(i)", i)))
            defer { if dragIndex == i { paintDropLine(R(left, y, tableWidth, 2.0)) } }
            if done { continue }
            let ink = NSColor.rowInk(selected: selected.contains(i), playing: i == current)
            let number = String(i + 1) + "."
            func right(_ text: String, _ edge: CGFloat) -> CGFloat {
                let width = ceil((text as NSString).size(withAttributes: [.font: font]).width)
                let origin = max(left, edge - width)
                label(text, R(origin, y, width + 1, rowHeight), 13, ink, menuFont: font)
                return origin
            }
            _ = right(number, textX - 1)
            var end = table.maxX - 3.5
            if let time = track.duration ?? (i == current && app.duration > 0 ? app.duration : nil) {
                end = right(trackTime(time), end) - 7
            }
            let bounds = R(textX, y, end - textX, rowHeight)
            NSBezierPath(rect: bounds).clipped {
                label(
                    track.title, R(textX - horizontal, y, bounds.width + horizontal, rowHeight), 13, ink,
                    menuFont: font)
            }
        }
    }

    func paintPlaylistButtons() {
        let roomy = size.width >= 520
        let footer = Footer(size, leftWidth: roomy ? 268 : 194.5)
        footer.draw()
        footerBank(
            footer.left.insetBy(dx: 6, dy: 5),
            keys: [
                ("Add", "Add", 60), ("Rem", "Rem", 62), ("Sel", "Sel", 58), ("Misc", "Misc", 66),
            ], symbolsOnly: !roomy)
        let actions = footer.actions.insetBy(dx: 6, dy: 5)
        let manage = R(actions.maxX - 113, actions.minY, 113, actions.height)
        let lcd = R(actions.minX, actions.minY, min(134.5, manage.minX - actions.minX - 3.5), actions.height)
        let total = rows.compactMap(\.duration).reduce(0, +)
        let duration = selectedTracks.compactMap(\.duration).reduce(0, +)
        let unknown = rows.contains { $0.duration == nil }
        footerDisplay(lcd, text: trackTime(duration) + "/" + trackTime(total) + (unknown ? "+" : ""))
        footerTrim(from: lcd.maxX, to: manage.minX, midY: lcd.midY)
        footerSocket("Manage", "Manage Playlist", in: manage)
    }
}
