import AppKit
import CoreServices

final class SkinLibrary {
    private var stream: FSEventStreamRef?
    fileprivate let queue = DispatchQueue(label: "skins", qos: .userInitiated)
    fileprivate(set) var waiting = 0
    struct Loaded {
        let theme: SkinTheme
        let warnings: [String]
        let files: [String]
        fileprivate var stamp: String
    }
    fileprivate var loaded: Loaded?
    private var outlines = [String: (stamp: String, theme: SkinTheme)]()
    var folder: URL {
        app.testing
            ? URL(fileURLWithPath: ".build/skins", isDirectory: true)
            : app.settingsURL.deletingLastPathComponent().appendingPathComponent("Skins", isDirectory: true)
    }

    static let shipped = Bundle.main.resourceURL?.appendingPathComponent("Skins", isDirectory: true)

    private static func stamp(_ folder: URL, _ files: [String] = []) -> String {
        ([SkinFile.fileName] + files).map { name in
            let facts = try? FileManager.default.attributesOfItem(
                atPath: folder.appendingPathComponent(name).resolvingSymlinksInPath().path)
            let date = (facts?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(date) \(facts?[.size] as? Int ?? 0)"
        }.joined(separator: "\n")
    }
    static func load(_ folder: URL) throws -> Loaded {
        let file = folder.appendingPathComponent(SkinFile.fileName)
        guard let data = try? Data(contentsOf: file) else {
            throw SkinError("There is no skin.json in " + folder.lastPathComponent)
        }
        let skin = try SkinFile(data)
        let files = skin.files
        let stamp = stamp(folder, files)
        return Loaded(theme: try skin.theme(in: folder), warnings: skin.warnings, files: files, stamp: stamp)
    }
    private func current(_ folder: URL) throws -> Loaded {
        if let loaded, loaded.theme.folder?.lastPathComponent == folder.lastPathComponent,
            loaded.stamp == Self.stamp(folder, loaded.files)
        {
            return loaded
        }
        let fresh = try Self.load(folder)
        loaded = fresh
        return fresh
    }
    private func outline(_ folder: URL) throws -> SkinTheme {
        let stamp = Self.stamp(folder)
        if let known = outlines[folder.lastPathComponent], known.stamp == stamp { return known.theme }
        let theme = try SkinFile(Data(contentsOf: folder.appendingPathComponent(SkinFile.fileName))).outline(in: folder)
        outlines[folder.lastPathComponent] = (stamp, theme)
        return theme
    }
    // Reads the skin that is about to be shown and lets go of the last one.
    func open(_ index: Int) -> SkinTheme {
        let theme = SkinTheme.all[index]
        guard !theme.isLoaded, let folder = theme.folder else { return theme }
        do {
            let fresh = try current(folder)
            SkinTheme.installed = SkinTheme.installed.map { skin in
                if skin === theme { return fresh.theme }
                guard skin.isLoaded, let folder = skin.folder else { return skin }
                return (try? outline(folder)) ?? skin
            }
            return fresh.theme
        } catch {
            app.flash("Skin: " + error.localizedDescription, seconds: 8)
            app.prefs.theme = SkinTheme.all.firstIndex { $0 === SkinTheme.current } ?? 0
            return SkinTheme.all[app.prefs.theme]
        }
    }

    // Keep the last working version while someone is halfway through an edit.
    @discardableResult
    func reload() -> String? {
        var problem: String?
        func skins(in folder: URL?) -> [URL] {
            guard let folder else { return [] }
            let found = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            return (found ?? []).sorted { $0.path < $1.path }
        }
        let shipped = app.testing ? [] : skins(in: Self.shipped)
        let names = Set(shipped.map(\.lastPathComponent))
        let folders = shipped + skins(in: folder).filter { !names.contains($0.lastPathComponent) }
        SkinTheme.installed = folders.compactMap { url in
            guard FileManager.default.fileExists(atPath: url.appendingPathComponent(SkinFile.fileName).path)
            else { return nil }
            do {
                guard url.lastPathComponent == app.prefs.skin else { return try outline(url) }
                let loaded = try current(url)
                problem = loaded.warnings.first ?? problem
                return loaded.theme
            } catch {
                if url.lastPathComponent == app.prefs.skin || problem == nil {
                    problem = error.localizedDescription
                }
                return SkinTheme.installed.first { $0.folder?.lastPathComponent == url.lastPathComponent }
            }
        }
        if let name = app.prefs.skin {
            app.prefs.theme = index(of: name) ?? 0
        } else if app.prefs.theme >= SkinTheme.builtIn.count {
            app.prefs.theme = 0
        }
        return problem
    }
    func index(of name: String) -> Int? {
        SkinTheme.all.firstIndex { $0.folder?.lastPathComponent == name }
    }

    func watch() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let callback: FSEventStreamCallback = { _, _, _, _, _, _ in app.skinsChanged() }
        guard
            let stream = FSEventStreamCreate(
                nil, callback, nil, [folder.path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.25,
                FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents))
        else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    private func destination(for name: String) -> URL {
        let safe = name.oneLine.replacing(/[\/:]/, with: "-").trimmingCharacters(
            in: CharacterSet(charactersIn: ". "))
        return folder.appendingPathComponent(safe.isEmpty ? "Skin" : safe, isDirectory: true)
    }

    static let packageTypes = [SkinFile.packageType, "wsz", ClassicSkin.largeType, "wal"]

    // An old skin becomes a normal skin folder. The note says what could not come along.
    static func unpack(_ file: URL, to folder: URL, progress: ((Double) -> Void)? = nil) throws -> (
        skin: SkinFile, note: String?
    ) {
        let archive = try SkinArchive(file)
        let name = file.deletingPathExtension().lastPathComponent
        let type = file.pathExtension.lowercased()
        if type == SkinFile.packageType { return (try archive.unpack(to: folder, progress: progress), nil) }
        var note: String?
        if type == "wsz" {
            try ClassicSkin(archive, to: folder, progress: progress).convert(name)
        } else if type == ClassicSkin.largeType {
            try ClassicSkin(archive, to: folder, isLarge: true).convert(name)
        } else {
            let modern = try ModernSkin(archive, to: folder)
            try modern.convert(name)
            if modern.scripts > 0 {
                note = """
                    Its pictures, buttons, sliders and text are here. It also has \
                    \(modern.scripts) compiled \(modern.scripts == 1 ? "script" : "scripts") that only run \
                    in Winamp, so anything they moved or animated stays still.
                    """
            }
        }
        return (try SkinFile(Data(contentsOf: folder.appendingPathComponent(SkinFile.fileName))), note)
    }

    func install(_ file: URL, progress: ((String, Double) -> Void)? = nil) throws -> (
        folder: String, skin: SkinFile, note: String?, loaded: Loaded
    ) {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = try files.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true)
        defer { try? files.removeItem(at: temporary) }
        let unpacked = temporary.appendingPathComponent("skin", isDirectory: true)
        try files.createDirectory(at: unpacked, withIntermediateDirectories: true)
        var file = file
        if !app.testing, file.pathExtension.lowercased() == "wsz",
            let redrawn = SkinDirectory.download(
                file, to: temporary, progress: { progress?("Downloading the 3D version…", $0 * 0.8) })
        {
            file = redrawn
            progress?("Installing…", 0.85)
        }
        let isPackage = file.pathExtension.lowercased() == SkinFile.packageType
        let (skin, note) = try Self.unpack(file, to: unpacked) {
            if isPackage { progress?("Unpacking…", $0 * 0.5) } else { progress?("Redrawing the pictures…", $0) }
        }
        let theme = try skin.theme(in: unpacked) { if isPackage { progress?("Loading the pictures…", 0.5 + $0 * 0.5) } }
        let target = destination(for: skin.name)
        if files.fileExists(atPath: target.path) { try files.trashItem(at: target, resultingItemURL: nil) }
        try files.moveItem(at: unpacked, to: target)
        theme.folder = target
        let stamp = Self.stamp(target, skin.files)
        return (
            target.lastPathComponent, skin, note,
            Loaded(theme: theme, warnings: skin.warnings, files: skin.files, stamp: stamp)
        )
    }

    func create(_ name: String) throws -> URL {
        let target = destination(for: name)
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw SkinError("There is already a skin named “\(name)”.")
        }
        guard let guide = Bundle.main.url(forResource: "SKINS", withExtension: "md") else {
            throw SkinError("The skin guide is missing from the app.")
        }
        let title = String(decoding: try JSONEncoder().encode(name), as: UTF8.self)
        let starter = """
            {
              "format": 1,
              "name": \(title),
              "colors": {
                "case": "#CBD2DF",
                "display": "#294980",
                "displayText": "#FFFFFF",
                "lamp": "#409FFF"
              },
              "art": {}
            }

            """
        _ = try SkinFile(Data(starter.utf8))
        let text = try String(contentsOf: guide, encoding: .utf8).replacing(
            "/Applications/Winamp.app", with: Bundle.main.bundlePath)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data(starter.utf8).write(to: target.appendingPathComponent(SkinFile.fileName))
        try Data(text.utf8).write(to: target.appendingPathComponent("AGENTS.md"))
        return target
    }
}

extension App {
    func receive(_ urls: [URL], replace: Bool) {
        let packages = urls.filter { $0.isFileURL && SkinLibrary.packageTypes.contains($0.pathExtension.lowercased()) }
        for package in packages { installSkin(package) }
        let media = urls.filter { !packages.contains($0) }
        if !media.isEmpty { add(media.flatMap(Playlist.read), replace: replace) }
    }
    // Redrawing the pictures of an old skin takes a few seconds, so the player keeps going meanwhile.
    private func installSkin(_ package: URL) {
        flash("Installing " + package.deletingPathExtension().lastPathComponent + "…", seconds: 60)
        let skins = skins
        skins.waiting += 1
        let type = package.pathExtension.lowercased()
        let status = SkinProgress(
            package.deletingPathExtension().lastPathComponent,
            step: type == "wsz" ? "Looking for the 3D version…" : "Installing…")
        var window: NSWindow?
        var isDone = testing
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if !isDone { window = status.show() } }
        skins.queue.async {
            let result = Result {
                try skins.install(package) { step, share in
                    RunLoop.main.perform(inModes: [.common]) { status.show(step, share) }
                }
            }
            RunLoop.main.perform(inModes: [.common]) {
                skins.waiting -= 1
                self.messageUntil = .distantPast
                isDone = true
                do {
                    let (folder, skin, note, loaded) = try result.get()
                    skins.loaded = loaded
                    self.selectSkin(folder)
                    window?.orderOut(nil)
                    self.flash(
                        "Installed " + skin.name + (skin.author.isEmpty ? "" : " by " + skin.author),
                        seconds: 4)
                    if let note {
                        PlayerDialog("Install Skin", text: skin.name + " is installed.\n\n" + note).run()
                    }
                } catch {
                    window?.orderOut(nil)
                    PlayerDialog(
                        "Install Skin", text: package.lastPathComponent + "\n" + error.localizedDescription
                    ).showError()
                }
            }
        }
    }
    func selectSkin(_ folder: String?) {
        prefs.skin = folder
        if folder == nil { prefs.theme = 0 }
        skins.reload()
        configureWindows()
        player.themes.select(prefs.theme)
        playSound("start")
        save()
    }
    func skinsChanged() {
        var problem = skins.reload()
        configureWindows()
        problem = problem ?? visualProblem()
        player.themes.select(prefs.theme)
        if let problem { flash("Skin: " + problem, seconds: 8) }
    }
    func newSkin() {
        guard let name = prompt("New Skin", placeholder: "Skin name") else { return }
        do {
            let folder = try skins.create(name)
            selectSkin(folder.lastPathComponent)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(
                "Read AGENTS.md in \"\(folder.path)\", then edit that Winamp for Mac skin. Here is what I want: ",
                forType: .string)
            PlayerDialog(
                "New Skin",
                text: """
                    \(name) is ready, and instructions for your AI agent are on the clipboard. \
                    Paste them to your agent and describe the skin you want.

                    The player updates each time your agent saves. To point at something, choose \
                    Options, Skins, Pick a Part and click it, then paste what it copies.
                    """,
                links: [("Open Folder", folder)]
            ).run()
        } catch { PlayerDialog("New Skin", text: error.localizedDescription).showError() }
    }
}
