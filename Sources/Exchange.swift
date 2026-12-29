import AppKit

// Winamp stores each slider as 0 (+12 dB) to 63 (-12 dB), ten bands first and the preamp last.
enum EqualizerFile {
    private static let header = Data("Winamp EQ library file v1.1".utf8) + Data([0x1a]) + Data("!--".utf8)
    private static let nameLength = 257

    static func read(_ data: Data) throws -> [(name: String, gains: [Double])] {
        guard data.starts(with: header) else { throw TagFailure("This isn’t a Winamp equalizer file.") }
        var result: [(String, [Double])] = []
        var at = header.count
        while at + nameLength + 11 <= data.count {
            let bytes = [UInt8](data[data.startIndex + at..<data.startIndex + at + nameLength + 11])
            let name = String(data: Data(bytes.prefix { $0 != 0 }), encoding: .windowsCP1252) ?? ""
            let gains = bytes[nameLength...].map { value -> Double in
                let gain = 12 - Double(min(63, value)) * 24 / 63
                return abs(gain) < 0.2 ? 0 : (gain * 10).rounded() / 10
            }
            result.append((name, [gains[10]] + gains[0..<10]))
            at += nameLength + 11
        }
        guard !result.isEmpty else { throw TagFailure("This equalizer file is empty.") }
        return result
    }
    static func write(_ name: String, _ gains: [Double]) -> Data {
        let text = (name.data(using: .windowsCP1252, allowLossyConversion: true) ?? Data()).prefix(nameLength - 1)
        let values = (gains[1...10] + [gains[0]]).map { UInt8(max(0, min(63, ((12 - $0) * 63 / 24 - 0.01).rounded()))) }
        return header + text + Data(count: nameLength - text.count) + Data(values)
    }
}

enum WebPage {
    static func write(_ tracks: [Track]) -> String {
        func safe(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
        let lengths = tracks.map(app.catalog.duration)
        let total = trackTime(lengths.compactMap { $0 }.reduce(0, +)) + (lengths.contains { $0 == nil } ? "+" : "")
        let rows = zip(tracks, lengths).map { track, length in
            let title = safe(track.title)
            let name = track.url.isFileURL ? title : "<a href=\"\(safe(track.location))\">\(title)</a>"
            return "<li><span>\(name)</span><time>\(length.map(trackTime) ?? "")</time></li>"
        }.joined(separator: "\n")
        return """
            <!DOCTYPE html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>Winamp Playlist</title>
            <style>
            body { margin: 0; padding: 40px 20px; background: #14244a; color: #fff; font: 15px/1.5 Arial, sans-serif }
            main { max-width: 640px; margin: auto }
            h1 { margin: 0; font-size: 24px }
            p { margin: 4px 0 24px; color: #b0d8ff }
            ol { margin: 0; padding: 0; list-style: none; counter-reset: song }
            li { display: flex; gap: 12px; padding: 7px 0; border-bottom: 1px solid #31508d; counter-increment: song }
            li::before { content: counter(song) "."; min-width: 28px; text-align: right; color: #b0d8ff }
            span { flex: 1; overflow-wrap: anywhere }
            time { font-variant-numeric: tabular-nums; color: #b0d8ff }
            a { color: inherit }
            </style>
            </head>
            <body>
            <main>
            <h1>Winamp Playlist</h1>
            <p>\(tracks.count) \(tracks.count == 1 ? "song" : "songs"), \(total)</p>
            <ol>
            \(rows)
            </ol>
            </main>
            </body>
            </html>

            """
    }
}

extension App {
    private func write(_ data: Data, _ mode: FileDialog.Mode, _ title: String) {
        let panel = FileDialog(mode)
        guard panel.run(), let file = panel.urls.first else { return }
        do {
            try data.write(to: file, options: panel.replacing ? .atomic : .withoutOverwriting)
            flash("Saved " + file.lastPathComponent)
        } catch { PlayerDialog(title, text: error.localizedDescription).showError() }
    }
    func saveWebPage() {
        guard !prefs.queue.tracks.isEmpty else {
            flash("The playlist is empty")
            return
        }
        write(Data(WebPage.write(prefs.queue.tracks).utf8), .saveWebPage, "Save as Web Page")
    }
    func saveEqualizerFile() {
        let name = presets.first { $0.value == prefs.gains }?.key ?? "Entry1"
        write(EqualizerFile.write(name, prefs.gains), .saveEqualizer, "Save Equalizer File")
    }
    func loadEqualizerFile() {
        let panel = FileDialog(.equalizer)
        guard panel.run() else { return }
        do {
            var taken = presets
            for file in panel.urls {
                guard file.isRegularFile, try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 < 256_000 else {
                    throw TagFailure("This isn’t a Winamp equalizer file.")
                }
                let entries = try EqualizerFile.read(Data(contentsOf: file))
                for (i, entry) in entries.enumerated() {
                    let plain = entry.name.isEmpty || entry.name == "Entry1"
                    let base = plain ? file.deletingPathExtension().lastPathComponent + (i > 0 ? " \(i + 1)" : "") : entry.name
                    var name = base
                    var copy = 2
                    while let old = taken[name], old != entry.gains {
                        name = base + " \(copy)"
                        copy += 1
                    }
                    taken[name] = entry.gains
                    prefs.presets[name] = entry.gains
                }
                prefs.gains = entries[0].gains
            }
            prefs.eq = true
            updateEQ(saveGains: true)
            reportEQ("Equalizer file loaded")
        } catch { PlayerDialog("Load Equalizer File", text: error.localizedDescription).showError() }
    }

    func showInfo(_ tracks: [Track]) {
        if !tracks.isEmpty { SongDialog(tracks).run() }
    }
    func reveal(_ tracks: [Track]) {
        let files = tracks.compactMap(offline.file).filter { FileManager.default.fileExists(atPath: $0.path) }
        if files.isEmpty { flash("This song isn’t saved on this Mac") } else {
            NSWorkspace.shared.activateFileViewerSelecting(files)
        }
    }
    func editSmartList(_ id: String?) {
        let old = catalog.store.smart.firstIndex { $0.id == id }
        let dialog = SmartListDialog(old.map { catalog.store.smart[$0] })
        guard dialog.run() else { return }
        if let old { catalog.store.smart[old] = dialog.list } else { catalog.store.smart.append(dialog.list) }
        library.choose("smart:" + dialog.list.id)
    }
    func confirm(_ title: String, _ text: String, _ button: String) -> Bool {
        PlayerDialog(title, text: text, primary: button, secondary: "Cancel").run()
    }
}
