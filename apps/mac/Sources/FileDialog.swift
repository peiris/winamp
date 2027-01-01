import AppKit

final class FileDialog: DialogSurface {
    enum Mode {
        case audio, playlists, folders, save, equalizer, saveEqualizer, saveWebPage, skins

        var saves: Bool { [.save, .saveEqualizer, .saveWebPage].contains(self) }
        var suggestion: String {
            self == .saveWebPage ? "Playlist.html" : self == .saveEqualizer ? "Equalizer.eqf" : "Playlist.m3u8"
        }
        func accepts(_ url: URL) -> Bool {
            let ext = url.pathExtension.lowercased()
            switch self {
            case .folders: return false
            case .save: return ["m3u", "m3u8"].contains(ext)
            case .equalizer, .saveEqualizer: return ["eqf", "q1"].contains(ext)
            case .saveWebPage: return ["html", "htm"].contains(ext)
            case .playlists: return Playlist.lists.contains(ext)
            case .skins: return SkinLibrary.packageTypes.contains(ext)
            case .audio: return Playlist.audio.contains(ext) || Mode.playlists.accepts(url)
            }
        }
    }
    private static var lastFolder = FileManager.default.homeDirectoryForCurrentUser
    let mode: Mode
    private(set) var directory: URL
    private(set) var items: [URL] = []
    private(set) var urls: [URL] = []
    private(set) var replacing = false
    private var selection = IndexSet()
    private var anchor = 0
    private var cursor = -1
    private var offset = 0
    private var errorText = ""
    private var showsHidden = false
    private let page: Int
    private let viewport: R
    let location: PlayerField
    let filename: PlayerField
    override var initialFocus: NSView { mode.saves ? filename : self }

    init(_ mode: Mode, append: Bool = false, directory: URL? = nil) {
        self.mode = mode
        let title: String
        switch mode {
        case .audio: title = append ? "Add Files" : "Open Files"
        case .playlists: title = "Open Playlist"
        case .folders: title = append ? "Add Folder" : "Open Folder"
        case .save: title = "Save Playlist"
        case .equalizer: title = "Load Equalizer File"
        case .saveEqualizer: title = "Save Equalizer File"
        case .saveWebPage: title = "Save as Web Page"
        case .skins: title = "Import Skin"
        }
        let available =
            (app.main.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1024, height: 768)
        let width = max(425, min(590.5, floor(available.width / app.prefs.scale) - 12))
        let extra: CGFloat = mode.saves ? 32.5 : 0
        page = min(14, max(4, Int((available.height / app.prefs.scale - 137 - extra) / 19)))
        viewport = R(9.5, 83, width - 19 - LibraryScrollBar.width, CGFloat(page * 19))
        self.directory = directory ?? Self.lastFolder
        location = PlayerField(frame: R(17, 33.5, width - 182.5, 15.5))
        filename = PlayerField(frame: R(77, viewport.maxY + 11, width - 93.5, 15.5))
        super.init(
            title, size: NSSize(width: width, height: viewport.maxY + extra + 42),
            primary: mode.saves ? "Save" : append ? "Add" : "Open", secondary: "Cancel")
        location.setAccessibilityLabel("Folder path")
        location.lineBreakMode = .byTruncatingHead
        location.target = self
        location.action = #selector(goToPath)
        addSubview(location)
        if mode.saves {
            filename.setAccessibilityLabel("File name")
            filename.stringValue = mode.suggestion
            filename.target = self
            filename.action = #selector(accept)
            NotificationCenter.default.addObserver(
                self, selector: #selector(editedName), name: NSControl.textDidChangeNotification,
                object: filename)
            addSubview(filename)
        }
        visit(self.directory)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func editedName() {
        selection.removeAll()
        errorText = ""
        needsDisplay = true
    }

    private func visit(_ folder: URL) {
        do {
            let entries = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                options: showsHidden ? [] : [.skipsHiddenFiles])
            items = entries.filter {
                if $0.hasDirectoryPath {
                    return (try? $0.resourceValues(forKeys: [.isPackageKey]).isPackage) != true
                }
                return mode.accepts($0)
            }.sorted {
                if $0.hasDirectoryPath != $1.hasDirectoryPath { return $0.hasDirectoryPath }
                return $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
                    == .orderedAscending
            }
            directory = folder
            location.stringValue = directory.path
            selection.removeAll()
            cursor = -1
            anchor = 0
            offset = 0
            errorText = ""
            window?.makeFirstResponder(self)
        } catch {
            errorText = error.localizedDescription
            if window == nil { location.stringValue = folder.path }
        }
        needsDisplay = true
    }
    @objc private func goToPath() {
        let path = (location.stringValue as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: path, relativeTo: directory).standardizedFileURL
        if url.hasDirectoryPath {
            visit(url)
        } else if mode.accepts(url), FileManager.default.fileExists(atPath: url.path) {
            visit(url.deletingLastPathComponent())
            if let i = items.firstIndex(where: { $0.path == url.path }) { choose(i, flags: []) }
        } else {
            errorText = "Choose a folder or supported file."
            needsDisplay = true
        }
    }
    private func choose(_ i: Int, flags: NSEvent.ModifierFlags) {
        guard items.indices.contains(i) else { return }
        cursor = i
        if !mode.saves && flags.contains(.shift) {
            selection = IndexSet(integersIn: min(i, anchor)...max(i, anchor))
        } else if !mode.saves && flags.contains(.command) {
            if selection.contains(i) { selection.remove(i) } else { selection.insert(i) }
            anchor = i
        } else {
            selection = IndexSet(integer: i)
            anchor = i
        }
        if mode.saves && !items[i].hasDirectoryPath { filename.stringValue = items[i].lastPathComponent }
        offset = min(i, max(offset, i - page + 1))
        errorText = ""
        needsDisplay = true
    }
    override func accept() {
        if location.stringValue != directory.path {
            goToPath()
            return
        }
        guard FileManager.default.isReadableFile(atPath: directory.path) else {
            errorText = "Choose a folder you can access."
            needsDisplay = true
            return
        }
        let selected = selection.map { items[$0] }
        if mode != .folders, selected.count == 1, let folder = selected.first, folder.hasDirectoryPath {
            visit(folder)
            return
        }
        if mode.saves {
            var name = filename.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
                errorText = "Enter a file name."
                needsDisplay = true
                return
            }
            if !mode.accepts(directory.appendingPathComponent(name, isDirectory: false)) {
                name += "." + (mode.suggestion as NSString).pathExtension
            }
            let url = directory.appendingPathComponent(name, isDirectory: false)
            replacing = FileManager.default.fileExists(atPath: url.path)
            if replacing {
                guard
                    PlayerDialog(
                        "Replace File",
                        text: "Replace “" + name + "”? The existing file will be overwritten.",
                        primary: "Replace", secondary: "Cancel"
                    ).run()
                else { return }
            }
            urls = [url]
        } else if mode == .folders {
            urls = selected.isEmpty ? [directory] : selected
        } else {
            urls = selected.filter { !$0.hasDirectoryPath }
            guard !urls.isEmpty else {
                errorText = "Select a file to open."
                needsDisplay = true
                return
            }
        }
        Self.lastFolder = directory
        super.accept()
    }

    override var scrollBar: LibraryScrollBar? {
        LibraryScrollBar(
            viewport: viewport, page: CGFloat(page), maximum: CGFloat(max(0, items.count - page)),
            position: CGFloat(offset))
    }
    override func scroll(to position: CGFloat) {
        offset = max(0, min(items.count - page, Int(position.rounded())))
        needsDisplay = true
    }
    override func clicked(_ id: String, _ event: NSEvent) {
        if id.hasPrefix("entry:"), let i = Int(id.dropFirst(6)), items.indices.contains(i) {
            choose(i, flags: event.modifierFlags)
            if event.clickCount == 2 {
                if items[i].hasDirectoryPath { visit(items[i]) } else { accept() }
            }
            return
        }
        switch id {
        case "parent": visit(directory.deletingLastPathComponent())
        case "home": visit(FileManager.default.homeDirectoryForCurrentUser)
        case "go": goToPath()
        case "newFolder":
            guard let name = app.prompt("New Folder", placeholder: "Folder name"),
                name != ".", name != "..", !name.contains("/")
            else { return }
            let folder = directory.appendingPathComponent(name, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                visit(folder)
            } catch {
                errorText = error.localizedDescription
                needsDisplay = true
            }
        default: super.clicked(id, event)
        }
    }
    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags
        if flags.contains(.command) {
            switch event.keyCode {
            case 126:
                visit(directory.deletingLastPathComponent())
                return
            case 125 where items.indices.contains(cursor) && items[cursor].hasDirectoryPath:
                visit(items[cursor])
                return
            case 0 where !mode.saves:
                selection = IndexSet(
                    items.indices.filter { items[$0].hasDirectoryPath == (mode == .folders) })
                needsDisplay = true
                return
            case 47 where flags.contains(.shift):
                showsHidden.toggle()
                visit(directory)
                return
            default: break
            }
        }
        let next: Int
        switch event.keyCode {
        case 125: next = cursor + 1
        case 126: next = cursor - 1
        case 115: next = 0
        case 119: next = items.count - 1
        case 116: next = cursor - page
        case 121: next = cursor + page
        case 36, 76:
            if mode == .folders && items.indices.contains(cursor) && selection.count == 1 {
                visit(items[cursor])
            } else {
                super.keyDown(with: event)
            }
            return
        default:
            super.keyDown(with: event)
            return
        }
        choose(max(0, min(next, items.count - 1)), flags: flags)
    }

    override func rowName(_ i: Int) -> String? { items.indices.contains(i) ? items[i].lastPathComponent : nil }
    override func paintContent() {
        LibrarySearch.drawGlass(location.frame.insetBy(dx: -7, dy: -5.5))
        footerBank(
            R(w - 153.5, 31, 144, 20.5), keys: [("go", "Go", 41), ("parent", "Up", 41), ("home", "Home", 56.5)])
        let header = R(viewport.minX - 1, viewport.minY - 24, w - 17, 24)
        let divider = viewport.maxX - 85
        if paintHeader("dialog", header) { line(divider, header.minY, divider, header.maxY, NSColor(0x292938)) }
        label("Name", R(header.minX + 7, header.minY, 96, header.height), 13, .caseInk, as: "column")
        label("Type", R(divider + 7, header.minY, 77, header.height), 13, .caseInk, as: "column")
        paintList(viewport, "dialog")
        paintFrame(viewport)
        if items.isEmpty {
            let empty =
                mode == .folders ? "No subfolders" : mode == .audio ? "No audio or playlists"
                    : mode == .playlists || mode == .save ? "No playlists" : "No files of this type"
            label(empty, viewport, 13, .rowInk(selected: false), center: true, as: "empty")
        }
        for i in offset..<min(items.count, offset + page) {
            let item = items[i]
            let row = R(viewport.minX, viewport.minY + CGFloat(i - offset) * 19, viewport.width, 19)
            let id = "entry:" + String(i)
            hit(id, row)
            let kind = item.hasDirectoryPath ? "Folder" : item.pathExtension.uppercased()
            let done = paintLine(
                .dialog, row, item.lastPathComponent, on: selection.contains(i), hot: hover == id, index: i,
                more: ["detail": kind, "kind": item.hasDirectoryPath ? "folder" : "file"]
            ) {
                if selection.contains(i) {
                    fill(row, .selectedFace)
                } else if hover == id {
                    fill(row, NSColor.rowInk(selected: false).withAlphaComponent(0.12))
                }
            }
            if done { continue }
            let x = row.minX + 7
            icon(
                item.hasDirectoryPath ? "folder" : "file", P(x: x + 6.5, y: row.midY), 14,
                ink: .rowInk(selected: selection.contains(i))
            ) {
                if item.hasDirectoryPath {
                    fill(R(x, row.midY - 5.5, 5.5, 3.0), NSColor(0xffda78))
                    gradient(R(x, row.midY - 3.5, 13, 8.5), 0xffedac, 0xe6a63d)
                } else {
                    fill(R(x + 1, row.midY - 6, 9.5, 12), NSColor(0xd5e4ff))
                    for j in [-2.5, 0, 2.5] { fill(R(x + 3.0, row.midY + CGFloat(j), 6, 0.8), NSColor(0x28467d)) }
                }
            }
            label(
                item.lastPathComponent, R(x + 19, row.minY, divider - x - 24, 19), 13,
                .rowInk(selected: selection.contains(i)))
            label(kind, R(divider + 7, row.minY, 74.5, 19), 13, .rowInk(selected: selection.contains(i)))
        }
        if mode.saves {
            label("Name", R(14.5, filename.frame.midY - 8.5, 50.5, 17), 12.5, .caseInk, bold: true, as: "field")
            LibrarySearch.drawGlass(filename.frame.insetBy(dx: -7, dy: -5.5))
        }
    }
    override func paintFooterSpace(_ space: R) {
        if !errorText.isEmpty {
            label(errorText, space.insetBy(dx: 5, dy: 0), 12, .caseInk, as: "status")
            return
        }
        let count = selection.isEmpty ? items.count : selection.count
        let lcd = R(space.minX, space.minY, min(116.5, space.width - (mode.saves ? 98.5 : 0)), space.height)
        let suffix = selection.isEmpty ? (count == 1 ? " ITEM" : " ITEMS") : " SELECTED"
        footerDisplay(lcd, text: String(count) + suffix)
        if mode.saves {
            footerSocket("newFolder", "New Folder", in: R(space.maxX - 93.5, space.minY, 93.5, space.height))
        }
        footerTrim(from: lcd.maxX, to: space.maxX - (mode.saves ? 93.5 : 0), midY: space.midY)
    }
}
