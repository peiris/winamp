import AppKit

/// Draw the list on the library's own surface so it follows the search display
/// at every zoom level without taking first responder away from the field editor.
final class SearchSuggestions {
    private var lookup: Task<Void, Never>?
    private(set) var items = [String]()
    private(set) var selected: Int?
    private static let prefix = "suggestion:"

    func index(for id: String) -> Int? {
        guard id.hasPrefix(Self.prefix), let i = Int(id.dropFirst(Self.prefix.count)),
            items.indices.contains(i)
        else { return nil }
        return i
    }

    func highlight(_ id: String) {
        if let index = index(for: id) { selected = index }
    }

    func dismiss(in view: LibraryView) {
        lookup?.cancel()
        lookup = nil
        if index(for: view.hover) != nil { view.hover = "" }
        selected = nil
        if !items.isEmpty {
            items.removeAll()
            view.needsDisplay = true
        }
    }

    func update(in view: LibraryView) {
        dismiss(in: view)
        let query = view.search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !query.hasPrefix("/"), !query.contains("://"),
            !query.lowercased().hasPrefix("www."), Track.link(query) == nil,
            let editor = view.search.currentEditor() as? NSTextView, !editor.hasMarkedText()
        else { return }
        lookup = Task { @MainActor [weak self, weak view] in
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            let matches = try? await app.music.suggestions(query)
            guard !Task.isCancelled, let self, let view else { return }
            self.lookup = nil
            // Losing the key window cancels this task. Check the editor itself
            // here so a pending window activation cannot discard the response.
            guard view.window?.isVisible == true, view.search.currentEditor() != nil,
                view.search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) == query
            else { return }
            let recent = app.prefs.recent.filter {
                $0.youtube != nil && $0.title.localizedCaseInsensitiveContains(query)
            }
            self.present((matches ?? []) + recent.map(\.title), in: view)
        }
    }

    func present(_ choices: [String], in view: LibraryView) {
        var seen = Set<String>()
        let matches = choices.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        items = Array(matches.prefix(6))
        selected = nil
        view.needsDisplay = true
    }

    func submit(_ index: Int, in view: LibraryView, enqueue: Bool) {
        let query = items[index]
        dismiss(in: view)
        view.findMusic(query, enqueue: enqueue)
    }

    func handle(_ selector: Selector, in view: LibraryView) -> Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)), lookup != nil || !items.isEmpty {
            dismiss(in: view)
            return true
        }
        guard !items.isEmpty else { return false }
        switch selector {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            let down = selector == #selector(NSResponder.moveDown(_:))
            let current = selected ?? (down ? -1 : 0)
            selected = (current + (down ? 1 : -1) + items.count) % items.count
            view.hover = ""
            view.needsDisplay = true
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
            if selected == nil && selector == #selector(NSResponder.insertNewline(_:)) { return false }
            submit(selected ?? 0, in: view, enqueue: NSEvent.modifierFlags.contains(.shift))
        default: return false
        }
        return true
    }

    func draw(in view: LibraryView) {
        guard !items.isEmpty else { return }
        let bar = view.searchBar
        let left = bar.submit.minX
        let rowHeight: CGFloat = 21.5
        let panel = R(
            left - 2.5, bar.bounds.maxY - 1, bar.bounds.maxX - left + 1,
            CGFloat(items.count) * rowHeight + 6)
        let interior = panel.insetBy(dx: 2.5, dy: 2.5)
        paintPopup(panel)
        for (i, text) in items.enumerated() {
            let id = Self.prefix + String(i)
            let y = interior.minY + 0.5 + CGFloat(i) * rowHeight
            let row = R(left, y, interior.width, rowHeight)
            let highlighted = selected == i || view.pressed == id
            view.hit(id, row)
            let done = view.paintLine(
                .suggestion, row, text, on: highlighted, down: view.pressed == id, index: i
            ) {
                guard highlighted else { return }
                gradient(row, 0x7497d4, view.pressed == id ? 0x355d9b : 0x5176b7, .selection)
                line(left + 1, y + 0.4, row.maxX - 1, y + 0.4, NSColor(0xaac5ef), 0.6)
            }
            if done { continue }
            bar.magnifier(
                in: R(left, y, bar.submit.width, rowHeight),
                ink: .rowInk(selected: highlighted))
            let x = bar.text.minX
            label(
                text, R(x, y, row.maxX - x - 7, rowHeight), 13, .rowInk(selected: highlighted),
                menuFont: view.search.font)
        }
    }
}

func paintPopup(_ panel: R) {
    ornament("popup", in: panel, colors: [.body, .list]) {
        let rim = rounded(panel, 3.5)
        rim.metal([0xaab6ca, 0xf1f5ff, 0x939fb5])
        rim.edge(NSColor(0x11192d), 0.9)
        let well = rounded(panel.insetBy(dx: 2.5, dy: 2.5), 1.55)
        well.metal([0x132d5b, 0x1c3d7d, 0x18366b], .list)
        well.edge(NSColor(0x050f25), 0.8)
    }
}
