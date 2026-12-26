import AppKit

extension LibraryView {
    func paintLibraryControls() {
        let footer = Footer(size, leftWidth: sidebar - 1)
        let actions = footer.actions
        footer.draw()
        let keyWidth = min(83, footer.left.width - 64)
        let count = String(rows.count)
        let suffix = rows.count == 1 ? " ITEM" : " ITEMS"
        let lcd = footer.display(after: keyWidth)
        let fits = CGFloat(count.count + suffix.count) * 6 <= lcd.width - 7
        footerDisplay(lcd, text: fits ? count + suffix : count)
        let library = footer.leadingKey(width: keyWidth)
        footerSocket("libraryMenu", "Library", in: library)

        // A shared socket keeps adjacent keys together. Additional width goes
        // to the chrome rail, preserving the key proportions in wide libraries.
        let filterWidth: CGFloat = 75
        let filterSocket = R(actions.maxX - 5 - filterWidth, library.minY, filterWidth, library.height)
        let bank = R(
            actions.minX + 5, library.minY,
            min(294, filterSocket.minX - actions.minX - 10), library.height)
        let keys: [(String, String, CGFloat)] = [
            ("playSelection", "Play", 51), ("enqueue", "Enqueue", 68),
            section == "Bookmarks" ? ("edit", "Edit", 77) : ("bookmark", "Bookmark", 77),
            section == "Radio Browser" ? ("reload", "Reload", 66) : ("remove", "Remove", 66),
        ]
        footerBank(bank, keys: keys) { $0 == "reload" || !selected.isEmpty }
        footerTrim(from: bank.maxX, to: filterSocket.minX, midY: bank.midY)
        footerSocket(
            "filter", filter.isEmpty ? "Filter…" : "Clear filter", in: filterSocket, active: !filter.isEmpty)
    }
}
