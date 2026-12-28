import AppKit

extension LibraryView {
    func paintLibraryControls() {
        let footer = Footer(size, leftWidth: sidebar - 1)
        let actions = footer.actions
        footer.draw()
        let keyWidth = min(99.5, footer.left.width - 77)
        let count = String(rows.count)
        let suffix = rows.count == 1 ? " ITEM" : " ITEMS"
        let lcd = footer.display(after: keyWidth)
        let fits = CGFloat(count.count + suffix.count) * 7 <= lcd.width - 8.5
        footerDisplay(lcd, text: fits ? count + suffix : count)
        let library = footer.leadingKey(width: keyWidth)
        footerSocket("libraryMenu", "Library", in: library)

        // A shared socket keeps adjacent keys together. Additional width goes
        // to the chrome rail, preserving the key proportions in wide libraries.
        let filterWidth: CGFloat = 90
        let filterSocket = R(actions.maxX - 6 - filterWidth, library.minY, filterWidth, library.height)
        let bank = R(
            actions.minX + 6, library.minY,
            min(353, filterSocket.minX - actions.minX - 12), library.height)
        let keys: [(String, String, CGFloat)] = [
            ("playSelection", "Play", 61), ("enqueue", "Enqueue", 81.5),
            section == "Bookmarks" ? ("edit", "Edit", 92.5) : ("bookmark", "Bookmark", 92.5),
            section == "Radio Browser" ? ("reload", "Reload", 79) : ("remove", "Remove", 79),
        ]
        footerBank(bank, keys: keys, symbolsOnly: bank.width < 288) {
            $0 == "reload" || !selected.isEmpty
        }
        footerTrim(from: bank.maxX, to: filterSocket.minX, midY: bank.midY)
        footerSocket(
            "filter", filter.isEmpty ? "Filter…" : "Clear filter", in: filterSocket, active: !filter.isEmpty)
    }
}
