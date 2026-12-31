import AVFoundation
import AppKit

// macOS mounts an audio CD as a volume of AIFF files, one for each track.
enum AudioCD {
    static let formats: [(id: String, name: String, ext: String)] = [
        ("flac", "FLAC", "flac"), ("alac", "Apple Lossless", "m4a"), ("aac", "AAC", "m4a"), ("wav", "WAV", "wav"),
        ("aiff", "AIFF", "aiff"),
    ]
    private(set) static var discs: [URL] = []
    private static var observers: [NSObjectProtocol] = []

    static func watch(_ changed: @escaping () -> Void) {
        discs = mounted()
        let center = NSWorkspace.shared.notificationCenter
        observers = [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification].map {
            center.addObserver(forName: $0, object: nil, queue: .main) { _ in
                discs = mounted()
                changed()
            }
        }
    }
    private static func mounted() -> [URL] {
        (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? [])
            .filter { volume in
                var info = statfs()
                guard statfs(volume.path, &info) == 0 else { return false }
                return withUnsafeBytes(of: &info.f_fstypename) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
                    == "cddafs"
            }
    }
    static func tracks(on disc: URL) -> [Track] {
        let files = (try? FileManager.default.contentsOfDirectory(at: disc, includingPropertiesForKeys: nil)) ?? []
        return files.filter { ["aiff", "aif"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { file in
                var track = Track(file, title: file.deletingPathExtension().lastPathComponent)
                track.album = disc.lastPathComponent
                return track
            }
    }

    private static func settings(_ format: String, like source: AVAudioFormat) -> [String: Any] {
        var result: [String: Any] = [
            AVSampleRateKey: source.sampleRate, AVNumberOfChannelsKey: Int(source.channelCount),
        ]
        switch format {
        case "flac":
            result[AVFormatIDKey] = kAudioFormatFLAC
            result[AVLinearPCMBitDepthKey] = 16
        case "alac":
            result[AVFormatIDKey] = kAudioFormatAppleLossless
            result[AVEncoderBitDepthHintKey] = 16
        case "aac":
            result[AVFormatIDKey] = kAudioFormatMPEG4AAC
            result[AVEncoderBitRateKey] = 256_000
        default:
            result[AVFormatIDKey] = kAudioFormatLinearPCM
            result[AVLinearPCMBitDepthKey] = 16
            result[AVLinearPCMIsFloatKey] = false
            result[AVLinearPCMIsBigEndianKey] = format == "aiff"
        }
        return result
    }
    private static func copy(_ source: URL, to target: URL, as format: String, cancelled: () -> Bool) throws {
        let input = try AVAudioFile(forReading: source)
        let output = try AVAudioFile(
            forWriting: target, settings: settings(format, like: input.processingFormat),
            commonFormat: input.processingFormat.commonFormat, interleaved: input.processingFormat.isInterleaved)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 1 << 16) else {
            throw CocoaError(.fileWriteUnknown)
        }
        while input.framePosition < input.length, !cancelled() {
            try input.read(into: buffer)
            if buffer.frameLength == 0 { break }
            try output.write(from: buffer)
        }
    }
    private static func safe(_ name: String) -> String {
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty || cleaned.hasPrefix(".") ? "Audio CD" : cleaned
    }
    static func rip(
        _ tracks: [Track], as format: String, progress: @escaping (Int) -> Void, cancelled: @escaping () -> Bool,
        done: @escaping (Result<[URL], Error>) -> Void
    ) {
        guard let kind = formats.first(where: { $0.id == format }), let first = tracks.first else { return }
        let music = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0]
        let folder = music.appendingPathComponent("Winamp").appendingPathComponent(safe(first.album ?? "Audio CD"))
        DispatchQueue.global(qos: .userInitiated).async {
            var made = [URL]()
            let result = Result<[URL], Error> {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for (i, track) in tracks.enumerated() where !cancelled() {
                    DispatchQueue.main.async { progress(i) }
                    let target = folder.appendingPathComponent(safe(track.title)).appendingPathExtension(kind.ext)
                    let partial = target.appendingPathExtension("part")
                    try? FileManager.default.removeItem(at: partial)
                    do {
                        try copy(track.url, to: partial, as: format, cancelled: cancelled)
                    } catch {
                        try? FileManager.default.removeItem(at: partial)
                        throw error
                    }
                    if cancelled() {
                        try? FileManager.default.removeItem(at: partial)
                        break
                    }
                    _ = try FileManager.default.replaceItemAt(target, withItemAt: partial)
                    made.append(target)
                }
                return made
            }
            DispatchQueue.main.async { done(result) }
        }
    }
}

extension App {
    func playDisc(_ disc: URL) {
        add(AudioCD.tracks(on: disc), replace: true)
    }
    func ripDisc(_ disc: URL, as format: String) {
        guard ripping == nil else {
            flash("A CD is already being ripped")
            return
        }
        let tracks = AudioCD.tracks(on: disc)
        guard !tracks.isEmpty else {
            flash("This CD has no audio tracks")
            return
        }
        ripping = disc
        AudioCD.rip(
            tracks, as: format,
            progress: { [weak self] index in self?.flash("Ripping track \(index + 1) of \(tracks.count)", seconds: 3600) },
            cancelled: { [weak self] in self?.ripping != disc }
        ) { [weak self] result in
            guard let self else { return }
            let stopped = self.ripping != disc
            self.ripping = nil
            switch result {
            case .failure(let error):
                self.flash("Rip failed")
                PlayerDialog("Rip CD", text: error.localizedDescription).showError()
            case .success(let files):
                var known = Set(self.prefs.library.map(\.url))
                for file in files where known.insert(file).inserted { self.prefs.library.append(Track(file)) }
                self.catalog.noteAdditions()
                self.catalog.scan()
                self.refresh()
                self.flash(stopped ? "Rip stopped" : "Ripped \(files.count) tracks to Music")
            }
        }
    }
}
