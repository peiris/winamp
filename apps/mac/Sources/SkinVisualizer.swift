import AppKit
import Metal

struct SkinVisualizer {
    let name: String
    let file: String
    var source: String
    static let mostPoints = 200_000
    enum Shape: String, CaseIterable { case points, lines, triangles }
    enum Blend: String, CaseIterable { case add, over, solid }
    enum Layer: String, CaseIterable { case canvas, screen }
    var points = 0
    var shape = Shape.points
    var blend = Blend.add
    var layer = Layer.canvas
    var images: [SkinPicture] = []
    var key: String { [points > 0 ? "points" : "", shape.rawValue, blend.rawValue, layer.rawValue, source].joined(separator: " ") }
}

final class SkinShader {
    private static var cache = [String: Result<SkinShader, SkinError>]()
    static let device = MTLCreateSystemDefaultDevice()
    let picture, show: MTLRenderPipelineState
    let dots: MTLRenderPipelineState?
    let nearest: MTLDepthStencilState?
    private(set) var isBroken = false
    private static var waiting = Set<String>()
    private static let queue = DispatchQueue(label: "shaders", qos: .userInitiated)

    // Returns nothing until the shader is ready, because a hard one can take the compiler minutes.
    static func load(_ visual: SkinVisualizer) -> Result<SkinShader, SkinError>? {
        if app.testing || cache[visual.key] != nil { return compile(visual) }
        guard waiting.insert(visual.key).inserted else { return nil }
        queue.async {
            let result = make(visual)
            DispatchQueue.main.async {
                waiting.remove(visual.key)
                keep(result, for: visual)
                guard (SkinTheme.current.visualizers + [app.skinVisual].compactMap { $0 }).contains(where: { $0.key == visual.key })
                else { return }
                if case .failure(let error) = result { app.flash("Skin: " + error.localizedDescription, seconds: 8) }
                app.scope.needsDisplay = true
            }
        }
        return nil
    }
    static func compile(_ visual: SkinVisualizer) -> Result<SkinShader, SkinError> {
        if let result = cache[visual.key] { return result }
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
        cache[visual.key] = result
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
        let code = visual.source.replacingOccurrences(
            of: #"//[^\n]*|/\*[\s\S]*?\*/"#, with: " ", options: .regularExpression)
        func has(_ type: String, _ name: String) -> Bool {
            code.range(of: "\\b\(type)\\s+\(name)\\s*\\(", options: .regularExpression) != nil
        }
        // Skins from before these names existed may use them for something else.
        let isNew = code.range(of: #"\bPictures\b"#, options: .regularExpression) != nil
        let finishes = isNew && has("float4", "finish")
        let paints = isNew && has("float4", "paint")
        guard visual.points == 0 || isNew && has("Dot", "point") else {
            throw SkinError(visual.file + " needs a function Dot point(uint i, constant Sound &sound, Pictures from)")
        }
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(
                source: Self.start + (isNew ? Self.extras : "") + "\n#line 1\n" + visual.source + "\n"
                    + Self.end(isNew: isNew, finishes: finishes, points: visual.points > 0, paints: paints), options: nil)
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
        guard visual.points > 0 else {
            dots = nil
            nearest = nil
            return
        }
        let plan = MTLRenderPipelineDescriptor()
        plan.vertexFunction = library.makeFunction(name: "skinDot")
        plan.fragmentFunction = library.makeFunction(name: visual.shape == .points ? "skinDotRound" : "skinDotPaint")
        let paint = plan.colorAttachments[0]!
        paint.pixelFormat = visual.layer == .canvas ? .rgba16Float : .bgra8Unorm
        paint.writeMask = visual.layer == .canvas ? [.red, .green, .blue] : .all
        plan.depthAttachmentPixelFormat = .depth32Float
        if visual.blend != .solid {
            paint.isBlendingEnabled = true
            paint.sourceRGBBlendFactor = .sourceAlpha
            paint.destinationRGBBlendFactor = visual.blend == .add ? .one : .oneMinusSourceAlpha
            paint.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        dots = try device.makeRenderPipelineState(descriptor: plan)
        let test = MTLDepthStencilDescriptor()
        test.depthCompareFunction = visual.blend == .solid ? .less : .always
        test.isDepthWriteEnabled = visual.blend == .solid
        nearest = device.makeDepthStencilState(descriptor: test)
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
    private static func values(_ moment: Moment, _ stage: SkinStage, points: Int, width: Int, height: Int) -> [Float] {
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
        values += [stage.newest, stage.hasCover ? 1 : 0, Float(points), 0]
        return values
    }
    func encode(_ buffer: MTLCommandBuffer, _ visual: SkinVisualizer, _ moment: Moment, _ stage: SkinStage, to target: MTLTexture) {
        let canvases = stage.canvases
        var values = Self.values(
            moment, stage, points: visual.points, width: canvases[1].width, height: canvases[1].height)
        let length = MemoryLayout<Float>.stride * values.count
        let others = stage.textures(visual)
        func fill(_ state: MTLRenderPipelineState, from input: MTLTexture, to output: MTLTexture) {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = output
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            encoder.setRenderPipelineState(state)
            encoder.setFragmentTextures([input] + others, range: 0..<others.count + 1)
            encoder.setFragmentBytes(&values, length: length, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        func scatter(from input: MTLTexture, to output: MTLTexture) {
            guard let dots, let depth = stage.depth(for: output) else { return }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = output
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            pass.depthAttachment.texture = depth
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            pass.depthAttachment.storeAction = .dontCare
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            encoder.setRenderPipelineState(dots)
            encoder.setDepthStencilState(nearest)
            encoder.setVertexTextures([input] + others, range: 0..<others.count + 1)
            encoder.setFragmentTextures([input] + others, range: 0..<others.count + 1)
            encoder.setVertexBytes(&values, length: length, index: 0)
            encoder.setFragmentBytes(&values, length: length, index: 0)
            let kind: MTLPrimitiveType = visual.shape == .points ? .point : visual.shape == .lines ? .line : .triangle
            encoder.drawPrimitives(type: kind, vertexStart: 0, vertexCount: visual.points)
            encoder.endEncoding()
        }
        fill(picture, from: canvases[0], to: canvases[1])
        if visual.layer == .canvas { scatter(from: canvases[0], to: canvases[1]) }
        fill(show, from: canvases[1], to: target)
        if visual.layer == .screen { scatter(from: canvases[1], to: target) }
        stage.swap()
    }
    // The system stops a shader that never ends. Leave it off from then on.
    func fail() { isBroken = true }

    static func still(_ visual: SkinVisualizer, _ size: NSSize) throws -> CGImage {
        let shader = try compile(visual).get()
        let (width, height) = (Int(size.width), Int(size.height))
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        plan.usage = [.renderTarget, .shaderRead]
        plan.storageMode = .shared
        let stage = SkinStage()
        guard let queue = device?.makeCommandQueue(), let target = device?.makeTexture(descriptor: plan),
            stage.prepare(visual, width, height, queue)
        else { throw SkinError("Couldn’t draw " + visual.name) }
        func song(_ time: Float) -> (Int, Int) -> Float {
            let beat = (time * 2 + 100).truncatingRemainder(dividingBy: 1), bar = floor(time * 2 + 100)
            func random(_ n: Float) -> Float { abs(sin(n * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1) }
            return { i, side in
                let x = Float(i) / Float(Spectrum.detail)
                let drum = x < 0.25 ? 0.95 * exp(-beat * 4) : 0
                let hiss = 0.45 * exp(-beat * 9) * x
                let note = 0.3 + 0.35 * random(floor(bar / 2) + Float(side) * 0.13)
                let voice = 0.8 * exp(-pow((x - note) * 22, 2)) * (0.6 + 0.4 * sin(time * 3))
                let floor = 0.34 * (1 - x) + 0.14 * random(Float(i) + time * 31 + Float(side))
                return min(1, max(drum, voice, floor) + hiss)
            }
        }
        let before = Float(SkinStage.rows) / SkinStage.rate
        for i in 0..<SkinStage.rows { stage.listen(1 / SkinStage.rate, song: song(Float(i) / SkinStage.rate - before)) }
        var moment = Moment()
        moment.bass = Float(app.skinValue("bass"))
        moment.mid = Float(app.skinValue("mid"))
        moment.treble = Float(app.skinValue("treble"))
        for i in 0..<90 {
            moment.time = Float(i) / 60
            moment.beat = max(0, 1 - Float(i % 30) / 20)
            guard let buffer = queue.makeCommandBuffer() else { break }
            stage.listen(1 / 60, song: song(moment.time))
            shader.encode(buffer, visual, moment, stage, to: target)
            buffer.commit()
            buffer.waitUntilCompleted()
            if buffer.error != nil { throw SkinError(visual.file + " takes too long to draw") }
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
            float newest, hasCover, points, spare;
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
    private static let extras = """

        struct Pictures {
            texture2d<float> last, history, cover;
            array<texture2d<float>, 4> images;
            operator texture2d<float>() const { return last; }
        };
        struct Dot { float4 place; float4 color = float4(1); float size = 4; float2 uv = float2(0); };
        constexpr sampler skinRing(filter::linear, s_address::clamp_to_edge, t_address::repeat);
        inline float4 skinPast(constant Sound &sound, Pictures from, float x, float seconds) {
            float back = 1 + clamp(seconds, 0.0, 12.6) * \(Int(SkinStage.rate));
            float2 at = float2((clamp(x, 0.0, 1.0) * 255 + 0.5) / 256, (sound.newest - back + 0.5) / \(SkinStage.rows));
            return from.history.sample(skinRing, at, level(0));
        }
        inline float2 past(constant Sound &sound, Pictures from, float x, float seconds) {
            return skinPast(sound, from, x, seconds).rg;
        }
        inline float2 pastWave(constant Sound &sound, Pictures from, float x, float seconds) {
            return skinPast(sound, from, x, seconds).ba;
        }
        inline float4 camera(constant Sound &sound, float3 at, float3 eye, float3 target) {
            float3 z = normalize(target - eye), x = normalize(cross(float3(0, 1, 0), z)), y = cross(z, x);
            float3 p = float3(dot(at - eye, x), dot(at - eye, y), dot(at - eye, z));
            return float4(p.x * 1.7 / sound.aspect, p.y * 1.7, (p.z - 0.05) * 1.0005, p.z);
        }
        inline float random(float n) { return fract(sin(n * 12.9898 + 4.1414) * 43758.5453); }
        """
    private static func end(isNew: Bool, finishes: Bool, points: Bool, paints: Bool) -> String {
        let inputs = """
            constant Sound &sound [[buffer(0)]], texture2d<float> last [[texture(0)]]
            """ + (isNew ? """
            , texture2d<float> history [[texture(1)]], texture2d<float> cover [[texture(2)]],
            array<texture2d<float>, 4> images [[texture(3)]]
            """ : "")
        let gather = isNew ? "Pictures from = { last, history, cover, images };" : ""
        let from = isNew ? "from" : "last"
        var text = """
            fragment float4 skinPicture(SkinPoint in [[stage_in]], \(inputs)) {
                \(gather)
                float4 result = float4(visual(in.uv, sound, \(from)));
                result = select(result, float4(0), isnan(result));
                return \(finishes ? "clamp(result, -60000.0, 60000.0)" : "float4(clamp(result.rgb, 0.0, 64.0), 1)");
            }
            fragment float4 skinShow(SkinPoint in [[stage_in]], \(inputs)) {
                \(gather)
                float4 result = \(finishes ? "float4(finish(in.uv, sound, from))" : "float4(last.sample(smooth, in.uv).rgb, 1)");
                float grain = fract(sin(dot(in.place.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
                float3 color = saturate(result.rgb + grain / 255);
                return float4(color, max(max3(color.r, color.g, color.b), saturate(result.a - 1)));
            }

            """
        guard points else { return text }
        text += """
            struct SkinDot { float4 place [[position]]; float size [[point_size]]; float4 color; float2 uv; float wide; };
            vertex SkinDot skinDot(uint i [[vertex_id]], \(inputs)) {
                \(gather)
                Dot dot = point(i, sound, from);
                bool bad = any(isnan(dot.place)) || dot.size <= 0;
                float size = clamp(dot.size, 0.0, 200.0);
                return { bad ? float4(2, 2, 2, 1) : dot.place, max(1.0, size), dot.color, dot.uv, size };
            }
            fragment float4 skinDotPaint(SkinDot in [[stage_in]], \(inputs)) {
                \(gather)
                \(paints ? "Dot dot = { in.place, in.color, in.wide, in.uv }; return float4(paint(dot, sound, from));" : "return in.color;")
            }
            fragment float4 skinDotRound(SkinDot in [[stage_in]], float2 spot [[point_coord]], \(inputs)) {
                \(gather)
                float4 color = in.color;
                \(paints ? "Dot dot = { in.place, in.color, in.wide, spot }; color = float4(paint(dot, sound, from));" : """
                float edge = length(spot - 0.5) * max(1.0, in.wide);
                color.a *= in.wide < 2 ? min(1.0, in.wide) : 1 - smoothstep(in.wide * 0.5 - 1, in.wide * 0.5, edge);
                """)
                if (color.a <= 0.01) discard_fragment();
                return color;
            }
            """
        return text
    }
}

extension App {
    static let classics: [SkinVisualizer] = {
        guard let folder = Bundle.main.url(forResource: "Visualizers", withExtension: nil),
            let loaded = try? SkinLibrary.load(folder)
        else { return [] }
        return loaded.theme.visualizers
    }()
    var classicVisual: SkinVisualizer? {
        prefs.classic.flatMap { file in Self.classics.first { $0.file == file } }
    }
    var skinVisual: SkinVisualizer? {
        let visuals = SkinTheme.current.visualizers
        return skinScene.flatMap { visuals.indices.contains($0) ? visuals[$0] : nil } ?? classicVisual
    }
    var showsMilkdrop: Bool {
        MilkdropView.isAvailable
            && (skinVisual != nil || prefs.milkdrop ?? !SkinTheme.current.hasArt(for: "visualizer"))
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
        leavePresets()
        skinScene = index
        announceVisual()
    }
    func chooseClassic(_ index: Int) {
        leavePresets()
        skinScene = nil
        prefs.classic = Self.classics[index].file
        announceVisual()
    }
    func showScene(_ index: Int) {
        leavePresets()
        skinScene = nil
        prefs.classic = nil
        prefs.milkdrop = true
        chooseScene(index)
        scope.needsDisplay = true
    }
    func choosePlain(_ mode: Int) {
        leavePresets()
        skinScene = nil
        prefs.classic = nil
        prefs.milkdrop = false
        prefs.visual = mode
        if mode == 2 { spectrum.reset() }
        scope.needsDisplay = true
    }
    var showsVisualizer: Bool { MilkdropView.isAvailable && video.isVisible && video.contentView === scope }
    var visualName: String {
        guard showsVisualizer, showsMilkdrop else { return visualizationNames[prefs.visual] }
        return skinVisual?.name ?? MilkdropScene.all[(prefs.scene ?? 0) % MilkdropScene.all.count].name
    }
    func nextVisual() {
        guard showsVisualizer else {
            prefs.visual = prefs.visual == 0 ? 1 : 0
            flash(visualizationNames[prefs.visual])
            return
        }
        let own = SkinTheme.current.visualizers.count
        let classics = Self.classics
        let firstScene = 2 + own + classics.count
        var place = prefs.visual == 2 ? 0 : prefs.visual + 1
        if let skinScene, skinScene < own {
            place = 3 + skinScene
        } else if let index = classics.firstIndex(where: { $0.file == prefs.classic }) {
            place = 3 + own + index
        } else if showsMilkdrop {
            place = firstScene + (prefs.scene ?? 0) % MilkdropScene.all.count + 1
        }
        place %= firstScene + MilkdropScene.all.count
        if place < 2 {
            choosePlain(place)
            flash(visualizationNames[place])
        } else if place < 2 + own {
            chooseVisual(place - 2)
        } else if place < firstScene {
            chooseClassic(place - 2 - own)
        } else {
            showScene(place - firstScene)
        }
    }
    private func announceVisual() {
        if let skinVisual {
            flash(skinVisual.name)
            fullscreen?.showCaption(skinVisual.name)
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
