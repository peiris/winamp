import Accelerate
import AppKit
import OpenGL.GL3

enum PresetKind: String, CaseIterable {
    case milkdrop, avs
    var title: String { self == .milkdrop ? "MilkDrop" : "AVS" }
    var fileType: String { self == .milkdrop ? "milk" : "avs" }
    private var folderName: String { self == .milkdrop ? "Milkdrop" : "AVS" }

    var folder: URL {
        let folder = app.settingsURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if self == .avs, let bundled = Bundle.main.url(forResource: "AVS", withExtension: nil) {
                try? FileManager.default.copyItem(at: bundled, to: folder.appendingPathComponent("Winamp"))
            }
        }
        return folder
    }
    private static var cache = [PresetKind: (read: Date, files: [URL])]()
    var files: [URL] {
        if let known = Self.cache[self], known.read.timeIntervalSinceNow > -5 { return known.files }
        var found = [URL]()
        let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        while let item = items?.nextObject() as? URL, found.count < 20_000 {
            if item.pathExtension.lowercased() == fileType { found.append(item) }
        }
        found.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        Self.cache[self] = (Date(), found)
        return found
    }
    func name(_ file: URL) -> String {
        let path = file.deletingPathExtension().path
        return path.hasPrefix(folder.path + "/") ? String(path.dropFirst(folder.path.count + 1)) : file.lastPathComponent
    }
}

protocol PresetView: NSView {
    var kind: PresetKind { get }
    func load(_ file: URL?)
}

// Winamp hands a visualizer 576 samples and 576 spectrum bytes for each channel.
final class VisData {
    static let length = 576
    private static let size = 1024
    private(set) var bytes = [CChar](repeating: 0, count: 4 * length)
    private(set) var floats = [Float](repeating: 0, count: 2 * length)
    private let fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
    private var signal = [Float](repeating: 0, count: size)
    private var real = [Float](repeating: 0, count: size / 2)
    private var imag = [Float](repeating: 0, count: size / 2)
    private var peak = 0, rising = 0, count = 0, last = 0

    // Returns whether this frame is a beat, found as AVS 2.81d finds it: the waveform's sum against a running peak.
    func fill() -> Bool {
        let meter = app.spectrum
        let live = app.status == .playing && meter.measured
        var sums = [0, 0]
        for (channel, source) in [meter.left, meter.right].enumerated() {
            let start = source.count - Self.length
            for i in 0..<Self.length {
                let sample = live ? source[start + i] : 0
                floats[i * 2 + channel] = sample
                let value = Int(max(-127, min(127, sample * 127)))
                bytes[(2 + channel) * Self.length + i] = CChar(value)
                sums[channel] += abs(value)
            }
            guard live else {
                for i in 0..<Self.length { bytes[channel * Self.length + i] = 0 }
                continue
            }
            source.withUnsafeBufferPointer { samples in
                vDSP.multiply(UnsafeBufferPointer(rebasing: samples[(source.count - Self.size)...]), window, result: &signal)
            }
            real.withUnsafeMutableBufferPointer { re in
                imag.withUnsafeMutableBufferPointer { im in
                    var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                    signal.withUnsafeBytes {
                        vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(Self.size / 2))
                    }
                    fft.forward(input: split, output: &split)
                }
            }
            for i in 0..<Self.length {
                let k = i * (Self.size / 2) / Self.length
                let level = (real[k] * real[k] + imag[k] * imag[k]).squareRoot() * 2 / Float(Self.size)
                let shown = (20 * log10(max(1e-6, level)) + 60) / 60 * 255
                bytes[channel * Self.length + i] = CChar(bitPattern: UInt8(max(0, min(255, shown))))
            }
        }
        let level = max(sums[0], sums[1])
        peak = (peak * 125 + rising * 3) / 128
        count += 1
        if level >= peak * 34 / 32, level > Self.length * 16 {
            defer {
                peak = (level + last) / 2
                last = level
            }
            if count > 0 {
                count = 0
                return true
            }
        } else if level > rising {
            rising = level
        } else {
            rising = rising * 14 / 16
        }
        return false
    }
}

final class ProjectMView: NSOpenGLView, PresetView {
    let kind = PresetKind.milkdrop
    private var engine: OpaquePointer?
    private var link: CADisplayLink?
    private var wanted: URL?
    private var loaded: URL?
    private let data = VisData()
    private var age = 0.0, stamp = 0.0

    init?(area: R) {
        let attributes: [NSOpenGLPixelFormatAttribute] = [
            UInt32(NSOpenGLPFAOpenGLProfile), UInt32(NSOpenGLProfileVersion4_1Core), UInt32(NSOpenGLPFAColorSize), 24,
            UInt32(NSOpenGLPFAAlphaSize), 8, UInt32(NSOpenGLPFADoubleBuffer), UInt32(NSOpenGLPFAAccelerated), 0,
        ]
        guard let format = NSOpenGLPixelFormat(attributes: attributes) else { return nil }
        super.init(frame: area, pixelFormat: format)
        wantsBestResolutionOpenGLSurface = true
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: P) -> NSView? { nil }

    // projectM draws into the window's own framebuffer, so it can only start once the view has one.
    override func prepareOpenGL() {
        super.prepareOpenGL()
        openGLContext?.makeCurrentContext()
        var swap: GLint = 1
        openGLContext?.setValues(&swap, for: .swapInterval)
        engine = projectm_create()
        guard let engine else { return }
        projectm_set_preset_locked(engine, true)
        projectm_set_fps(engine, 60)
        let folder = strdup(kind.folder.path)
        var paths: [UnsafePointer<CChar>?] = [UnsafePointer(folder)]
        projectm_set_texture_search_paths(engine, &paths, 1)
        free(folder)
        resize()
    }
    private func resize() {
        guard let engine else { return }
        let size = convertToBacking(bounds).size
        projectm_set_window_size(engine, Int(max(16, size.width)), Int(max(16, size.height)))
    }
    override func reshape() {
        super.reshape()
        openGLContext?.makeCurrentContext()
        openGLContext?.update()
        resize()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    func load(_ file: URL?) {
        wanted = file
        age = 0
    }
    @objc private func frame(_ link: CADisplayLink) {
        guard let engine, !isHidden, window?.occlusionState.contains(.visible) == true, let context = openGLContext
        else { return }
        age += min(0.1, max(0, link.timestamp - stamp))
        stamp = link.timestamp
        if age > 30, app.status == .playing { app.nextPreset(random: true) }
        context.makeCurrentContext()
        if wanted != loaded, let wanted {
            projectm_load_preset_file(engine, wanted.path, loaded != nil)
        }
        loaded = wanted
        _ = data.fill()
        projectm_pcm_add_float(engine, data.floats, UInt32(VisData.length), PROJECTM_STEREO)
        projectm_opengl_render_frame(engine)
        context.flushBuffer()
    }
    deinit {
        link?.invalidate()
        guard let engine else { return }
        openGLContext?.makeCurrentContext()
        projectm_destroy(engine)
    }
}

final class AVSView: NSView, PresetView {
    let kind = PresetKind.avs
    private var engine: AVS_Handle = 0
    private var link: CADisplayLink?
    private var pixels = [UInt32]()
    private let data = VisData()
    private var age = 0.0, stamp = 0.0

    override init(frame: R) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = .black
        layer?.contentsGravity = .resize
        engine = avs_init(kind.folder.path, AVS_AUDIO_EXTERNAL, AVS_BEAT_EXTERNAL)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: P) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    func load(_ file: URL?) {
        age = 0
        guard engine != 0, let file, let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size < 4_000_000, let preset = try? Data(contentsOf: file)
        else { return }
        let read = preset.withUnsafeBytes {
            avs_preset_set_legacy(engine, $0.bindMemory(to: UInt8.self).baseAddress, preset.count)
        }
        if !read { app.flash("AVS could not read " + file.lastPathComponent, seconds: 4) }
    }
    @objc private func frame(_ link: CADisplayLink) {
        guard engine != 0, !isHidden, window?.occlusionState.contains(.visible) == true else { return }
        age += min(0.1, max(0, link.timestamp - stamp))
        stamp = link.timestamp
        if age > 30, app.status == .playing { app.nextPreset(random: true) }
        // AVS draws on the processor, so it gets a picture of at most 640 points across.
        let scale = min(1, 640 / max(1, bounds.width))
        let width = max(64, Int(bounds.width * scale) & ~3), height = max(48, Int(bounds.height * scale) & ~1)
        if pixels.count != width * height { pixels = [UInt32](repeating: 0, count: width * height) }
        let beat = data.fill()
        _ = avs_audio_set_legacy(engine, data.bytes)
        let drawn = pixels.withUnsafeMutableBytes {
            avs_render_frame(engine, $0.baseAddress, width, height, -1, beat, AVS_PIXEL_RGB0_8)
        }
        guard drawn else { return }
        let image = pixels.withUnsafeMutableBytes { raw in
            CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)?.makeImage()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = image
        CATransaction.commit()
    }
    deinit {
        link?.invalidate()
        if engine != 0 { avs_free(engine) }
    }
}

extension App {
    var presetKind: PresetKind? { prefs.visualEngine.flatMap(PresetKind.init) }
    var presetFile: URL? {
        guard let kind = presetKind else { return nil }
        let files = kind.files
        return files.first { $0.path == prefs.visualPreset } ?? files.first
    }
    func makePresetView(_ frame: R) -> (any PresetView)? {
        guard let kind = presetKind else { return nil }
        let view: (any PresetView)? = kind == .milkdrop ? ProjectMView(area: frame) : AVSView(frame: frame)
        view?.load(presetFile)
        return view
    }
    func showPreset(_ kind: PresetKind, _ file: URL?, announce: Bool = true) {
        prefs.visualEngine = kind.rawValue
        prefs.visualPreset = file?.path
        if !video.isVisible && fullscreen == nil { showVideo() }
        scope.needsDisplay = true
        scope.preset?.load(presetFile)
        fullscreen?.preset?.load(presetFile)
        guard announce else { return }
        let name = file.map(kind.name) ?? (kind == .avs ? "Put .avs presets in the AVS folder" : kind.title)
        flash(name, seconds: file == nil && kind == .avs ? 6 : 1.4)
        fullscreen?.showCaption(name)
    }
    func nextPreset(random: Bool = false) {
        guard let kind = presetKind else { return }
        let files = kind.files
        guard files.count > 1 else {
            scope.preset?.load(presetFile)
            fullscreen?.preset?.load(presetFile)
            return
        }
        let now = files.firstIndex { $0.path == prefs.visualPreset } ?? 0
        let step = random ? Int.random(in: 1..<files.count) : 1
        showPreset(kind, files[(now + step) % files.count], announce: !random)
    }
    func leavePresets() {
        guard prefs.visualEngine != nil else { return }
        prefs.visualEngine = nil
        scope.needsDisplay = true
    }
}
