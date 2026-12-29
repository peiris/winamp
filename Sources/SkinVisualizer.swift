import AppKit
import Metal

struct SkinVisualizer {
    let name: String
    let file: String
    let source: String
}

final class SkinShader {
    private static var cache = [String: Result<SkinShader, SkinError>]()
    static let device = MTLCreateSystemDefaultDevice()
    let picture, show: MTLRenderPipelineState
    private(set) var isBroken = false
    private static var waiting = Set<String>()
    private static let queue = DispatchQueue(label: "shaders", qos: .userInitiated)

    // Returns nothing until the shader is ready, because a hard one can take the compiler minutes.
    static func load(_ visual: SkinVisualizer) -> Result<SkinShader, SkinError>? {
        if app.testing || cache[visual.source] != nil { return compile(visual) }
        guard waiting.insert(visual.source).inserted else { return nil }
        queue.async {
            let result = make(visual)
            DispatchQueue.main.async {
                waiting.remove(visual.source)
                keep(result, for: visual)
                guard SkinTheme.current.visualizers.contains(where: { $0.source == visual.source }) else { return }
                if case .failure(let error) = result { app.flash("Skin: " + error.localizedDescription, seconds: 8) }
                app.scope.needsDisplay = true
            }
        }
        return nil
    }
    static func compile(_ visual: SkinVisualizer) -> Result<SkinShader, SkinError> {
        if let result = cache[visual.source] { return result }
        let result = make(visual)
        keep(result, for: visual)
        return result
    }
    private static func make(_ visual: SkinVisualizer) -> Result<SkinShader, SkinError> {
        Result { try SkinShader(visual) }.mapError {
            $0 as? SkinError ?? SkinError(visual.file + ": " + $0.localizedDescription)
        }
    }
    private static func keep(_ result: Result<SkinShader, SkinError>, for visual: SkinVisualizer) {
        if cache.count > 60 { cache = [:] }
        cache[visual.source] = result
    }
    // The compiler can read any file these words name. A line that ends in a backslash continues on the next.
    private static func reachesFiles(_ source: String) -> Bool {
        let joined = source.replacingOccurrences(of: "\r", with: "\n", options: .literal)
            .replacingOccurrences(of: #"(\\|\?\?/)[ \t\x0B\f]*\n+"#, with: "", options: .regularExpression)
        return joined.range(
            of: #"\b(include|include_next|import|embed|module|__has_include|__has_include_next|__has_embed)\b|(#|%:|\?\?=)\s*line\b"#,
            options: .regularExpression) != nil
    }

    private init(_ visual: SkinVisualizer) throws {
        guard let device = Self.device else { throw SkinError("Visualizers need a Mac with Metal") }
        guard !Self.reachesFiles(visual.source) else {
            throw SkinError(
                visual.file + " can’t use #include, #import, #embed or #line, or those words in a comment")
        }
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(
                source: Self.start + "\n#line 1\n" + visual.source + "\n" + Self.end, options: nil)
        } catch { throw SkinError(visual.file + Self.explain(error.localizedDescription)) }
        func pipeline(_ name: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "skinCorners")
            plan.fragmentFunction = library.makeFunction(name: name)
            plan.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: plan)
        }
        picture = try pipeline("skinPicture", .rgba16Float)
        show = try pipeline("skinShow", .bgra8Unorm)
    }
    private static func explain(_ text: String) -> String {
        guard let match = text.firstMatch(of: /program_source:(\d+):\d+: error: ([^\n]+)/) else {
            return ": " + (text.split(separator: "\n").first.map(String.init) ?? text)
        }
        return " line \(match.1): \(match.2)"
    }

    struct Moment {
        var time: Float = 0, step: Float = 1 / 60, beat: Float = 0
        var bass: Float = 0, mid: Float = 0, treble: Float = 0
    }
    private static func values(_ moment: Moment, width: Int, height: Int) -> [Float] {
        let meter = app.spectrum
        var values: [Float] = [
            moment.time, moment.step, Float(width) / Float(max(1, height)), moment.beat, moment.bass, moment.mid,
            moment.treble, Float(app.skinValue("level")), Float(width), Float(height), Float(app.elapsed),
            Float(app.duration),
        ]
        values += meter.levels + meter.peaks + stride(from: 0, to: 512, by: 2).map { meter.wave[$0] }
        let theme = SkinTheme.current
        let ramp = theme.meter.isEmpty ? [theme.rgb(0xffffff, .spectrum)] : theme.meter
        for i in 0..<6 {
            let color = ramp[i * (ramp.count - 1) / 5]
            values += [16, 8, 0].map { Float((color >> $0) & 255) / 255 } + [1]
        }
        return values
    }
    func encode(_ buffer: MTLCommandBuffer, _ moment: Moment, canvases: [MTLTexture], to target: MTLTexture) {
        var values = Self.values(moment, width: canvases[1].width, height: canvases[1].height)
        for (state, input, output) in [(picture, canvases[0], canvases[1]), (show, canvases[1], target)] {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = output
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            encoder.setRenderPipelineState(state)
            encoder.setFragmentTexture(input, index: 0)
            encoder.setFragmentBytes(&values, length: MemoryLayout<Float>.stride * values.count, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
    }
    // The system stops a shader that never ends. Leave it off from then on.
    func fail() { isBroken = true }

    static func still(_ visual: SkinVisualizer, _ size: NSSize) throws -> CGImage {
        let shader = try compile(visual).get()
        let (width, height) = (Int(size.width), Int(size.height))
        func texture(_ format: MTLPixelFormat, shared: Bool) -> MTLTexture? {
            let plan = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: width, height: height, mipmapped: false)
            plan.usage = [.renderTarget, .shaderRead]
            plan.storageMode = shared ? .shared : .private
            return device?.makeTexture(descriptor: plan)
        }
        guard let queue = device?.makeCommandQueue(), let a = texture(.rgba16Float, shared: false),
            let b = texture(.rgba16Float, shared: false), let target = texture(.bgra8Unorm, shared: true)
        else { throw SkinError("Couldn’t draw " + visual.name) }
        var canvases = [a, b]
        guard let first = queue.makeCommandBuffer() else { throw SkinError("Couldn’t draw " + visual.name) }
        for canvas in canvases {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = canvas
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].storeAction = .store
            first.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        }
        first.commit()
        var moment = Moment()
        moment.bass = Float(app.skinValue("bass"))
        moment.mid = Float(app.skinValue("mid"))
        moment.treble = Float(app.skinValue("treble"))
        for i in 0..<90 {
            moment.time = Float(i) / 60
            moment.beat = max(0, 1 - Float(i % 30) / 20)
            guard let buffer = queue.makeCommandBuffer() else { break }
            shader.encode(buffer, moment, canvases: canvases, to: target)
            buffer.commit()
            buffer.waitUntilCompleted()
            if buffer.error != nil { throw SkinError(visual.file + " takes too long to draw") }
            canvases.swapAt(0, 1)
        }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(
            &bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard
            let context = CGContext(
                data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            let image = context.makeImage()
        else { throw SkinError("Couldn’t draw " + visual.name) }
        return image
    }

    private static let start = """
        #include <metal_stdlib>
        using namespace metal;
        struct Sound {
            float time, step, aspect, beat, bass, mid, treble, level, width, height, position, duration;
            float levels[20], peaks[20], wave[256];
            float4 colors[6];
        };
        struct SkinPoint { float4 place [[position]]; float2 uv; };
        constexpr sampler smooth(filter::linear, address::mirrored_repeat);
        vertex SkinPoint skinCorners(uint i [[vertex_id]]) {
            float2 uv = float2((i << 1) & 2, i & 2);
            return { float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1), uv };
        }
        inline float band(constant Sound &sound, float x) {
            float at = clamp(x, 0.0, 1.0) * 19;
            int low = min(18, int(at));
            return mix(sound.levels[low], sound.levels[low + 1], at - low);
        }
        inline float wave(constant Sound &sound, float x) {
            float at = clamp(x, 0.0, 1.0) * 255;
            int low = min(254, int(at));
            return mix(sound.wave[low], sound.wave[low + 1], at - low);
        }
        inline float3 color(constant Sound &sound, float x) {
            float at = clamp(x, 0.0, 1.0) * 5;
            int low = min(4, int(at));
            return mix(sound.colors[low].rgb, sound.colors[low + 1].rgb, at - low);
        }
        inline float3 hue(float x) { return clamp(abs(fract(x + float3(0, 2, 1) / 3) * 6 - 3) - 1, 0.0, 1.0); }
        """
    private static let end = """
        fragment float4 skinPicture(
            SkinPoint in [[stage_in]], constant Sound &sound [[buffer(0)]], texture2d<float> last [[texture(0)]]
        ) {
            float3 result = float3(visual(in.uv, sound, last).rgb);
            return float4(select(clamp(result, 0.0, 64.0), float3(0), isnan(result)), 1);
        }
        fragment float4 skinShow(
            SkinPoint in [[stage_in]], constant Sound &sound [[buffer(0)]], texture2d<float> art [[texture(0)]]
        ) {
            float grain = fract(sin(dot(in.place.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
            return float4(art.sample(smooth, in.uv).rgb + grain / 255, 1);
        }
        """
}

extension App {
    var skinVisual: SkinVisualizer? {
        let visuals = SkinTheme.current.visualizers
        return skinScene.flatMap { visuals.indices.contains($0) ? visuals[$0] : nil }
    }
    func adoptVisualizers() {
        let theme = SkinTheme.current
        guard visualTheme?.id != theme.id else { return }
        let same = visualTheme?.folder == theme.folder && visualTheme?.visualizers.isEmpty == false
        visualTheme = theme
        if theme.visualizers.isEmpty {
            skinScene = nil
        } else if !same || (skinScene ?? 0) >= theme.visualizers.count {
            skinScene = 0
        }
        scope.needsDisplay = true
    }
    func chooseVisual(_ index: Int?) {
        skinScene = index
        if let skinVisual {
            flash(skinVisual.name)
            if case .failure(let error) = SkinShader.load(skinVisual) { flash("Skin: " + error.localizedDescription, seconds: 8) }
        }
        scope.needsDisplay = true
    }
    func visualProblem() -> String? {
        for visual in SkinTheme.current.visualizers {
            if case .failure(let error) = SkinShader.load(visual) { return error.localizedDescription }
        }
        return nil
    }
}
