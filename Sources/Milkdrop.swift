import AppKit
import Metal
import QuartzCore

struct MilkdropScene {
    enum Motion: Float { case none, swirl, tunnel, ripple, flow, petals }
    enum Wave { case circle, scope, twin, stereo, burst, spiral, polygon }
    let name: String
    var zoom: Float = 1.01, rotation: Float = 0, warp: Float = 1, warpScale: Float = 1
    var speed: Float = 1, decay: Float = 0.97, motion = Motion.none, amount: Float = 1
    var hue: Float = 0.6, spread: Float = 0.3, saturation: Float = 0.8, echo: Float = 0
    var fold: Float = 0, shiftX: Float = 0, shiftY: Float = 0, glow: Float = 1.3
    var wave = Wave.circle
    var size: Float = 0.3

    static let all = [
        MilkdropScene(name: "Blue Whirlpool", rotation: 0.012, motion: .swirl, amount: 2, hue: 0.58, spread: 0.16),
        MilkdropScene(name: "Warp Speed", zoom: 1.035, warp: 0.3, decay: 0.965, motion: .tunnel, amount: 2, hue: 0.62, spread: 0.5, wave: .burst, size: 0.14),
        MilkdropScene(name: "Lava Lamp", zoom: 1.003, warp: 3.4, warpScale: 0.6, speed: 0.6, decay: 0.982, motion: .flow, amount: 1.6, hue: 0.02, spread: 0.12, saturation: 0.95, wave: .scope),
        MilkdropScene(name: "Kaleidoscope", zoom: 1.012, rotation: -0.006, warp: 1.6, motion: .petals, hue: 0.8, spread: 0.6, fold: 6, wave: .twin),
        MilkdropScene(name: "Aurora", zoom: 1.002, warp: 2.2, warpScale: 0.5, speed: 0.5, decay: 0.985, motion: .flow, amount: 1, hue: 0.42, spread: 0.3, shiftY: -1.6, glow: 1.1, wave: .scope, size: 0.2),
        MilkdropScene(name: "Ripple Tank", zoom: 1.008, warp: 0.4, decay: 0.972, motion: .ripple, amount: 2.4, hue: 0.52, spread: 0.12, echo: 0.3, wave: .circle, size: 0.16),
        MilkdropScene(name: "Neon Web", zoom: 0.988, rotation: 0.01, warp: 0.8, decay: 0.968, motion: .petals, amount: 1.5, hue: 0.88, spread: 0.45, echo: 0.4, wave: .stereo, size: 0.4),
        MilkdropScene(name: "Solar Flare", zoom: 1.024, warp: 1.8, warpScale: 1.4, decay: 0.96, motion: .tunnel, amount: 1, hue: 0.08, spread: 0.08, saturation: 0.95, glow: 1.6, wave: .burst, size: 0.2),
        MilkdropScene(name: "Deep Sea", zoom: 1.004, warp: 2.8, warpScale: 0.8, speed: 0.7, decay: 0.98, motion: .flow, amount: 2, hue: 0.5, spread: 0.1, saturation: 0.7, wave: .spiral, size: 0.3),
        MilkdropScene(name: "Crystal Cave", zoom: 1.016, rotation: 0.004, warp: 0.6, motion: .swirl, amount: -2, hue: 0.7, spread: 0.25, saturation: 0.6, echo: 0.5, fold: 8, wave: .polygon, size: 0.24),
        MilkdropScene(name: "Rainbow Road", zoom: 1.02, warp: 0.5, decay: 0.975, motion: .none, hue: 0, spread: 1, saturation: 0.9, shiftY: 2.4, wave: .scope, size: 0.3),
        MilkdropScene(name: "Black Hole", zoom: 0.975, rotation: 0.03, warp: 0.6, decay: 0.97, motion: .swirl, amount: 3, hue: 0.72, spread: 0.2, glow: 1.5, wave: .circle, size: 0.44),
        MilkdropScene(name: "Flower Machine", zoom: 1.01, rotation: 0.008, warp: 1, decay: 0.972, motion: .petals, amount: 3, hue: 0.92, spread: 0.3, fold: 5, wave: .spiral, size: 0.34),
        MilkdropScene(name: "Green Machine", zoom: 1.014, warp: 1.2, warpScale: 2, decay: 0.966, motion: .ripple, amount: 1, hue: 0.33, spread: 0.08, echo: 0.35, wave: .twin, size: 0.3),
        MilkdropScene(name: "Smoke Rings", zoom: 1.018, warp: 2, warpScale: 0.7, speed: 0.8, decay: 0.98, motion: .flow, amount: 1, hue: 0.6, spread: 0.05, saturation: 0.18, glow: 1, wave: .circle, size: 0.2),
        MilkdropScene(name: "Spinning Gem", zoom: 1.006, rotation: 0.02, warp: 0.3, decay: 0.965, motion: .tunnel, amount: -1, hue: 0.14, spread: 0.7, echo: 0.3, wave: .polygon, size: 0.32),
    ]
    fileprivate var values: [SIMD4<Float>] {
        [
            SIMD4(zoom, rotation, warp, warpScale), SIMD4(speed, decay, motion.rawValue, amount),
            SIMD4(hue, spread, saturation, echo), SIMD4(fold, shiftX, shiftY, glow),
        ]
    }
}

final class MilkdropView: NSView {
    private struct Vertex {
        var place: SIMD4<Float>
        var color: SIMD4<Float>
    }
    private static let device = MTLCreateSystemDefaultDevice()
    static var isAvailable: Bool { device != nil }
    private static let library = try? device?.makeLibrary(source: shader, options: nil)
    private let metal = CAMetalLayer()
    private var commands: MTLCommandQueue?
    private var warp, draw, show: MTLRenderPipelineState?
    private var canvases: [MTLTexture] = []
    private var shown = ""
    private var link: CADisplayLink?
    private var last = 0.0, time: Float = Float.random(in: 0..<100)
    private var from = 0, to = 0
    private var blend: Float = 1
    private var sceneAge = 0.0
    private var bass: Float = 0, mid: Float = 0, treble: Float = 0, average: Float = 0.3, beat: Float = 0

    override init(frame: R) {
        super.init(frame: frame)
        wantsLayer = true
        layer = metal
        metal.device = Self.device
        metal.pixelFormat = .bgra8Unorm
        metal.framebufferOnly = true
        metal.backgroundColor = .black
        commands = Self.device?.makeCommandQueue()
        warp = pipeline("fullscreen", "warp", .rgba16Float)
        draw = pipeline("waveVertex", "waveFragment", .rgba16Float, additive: true)
        show = pipeline("fullscreen", "show", .bgra8Unorm)
        to = (app.prefs.scene ?? 0) % MilkdropScene.all.count
        from = to
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: P) -> NSView? { nil }

    private func pipeline(_ vertex: String, _ fragment: String, _ format: MTLPixelFormat, additive: Bool = false)
        -> MTLRenderPipelineState?
    {
        let plan = MTLRenderPipelineDescriptor()
        plan.vertexFunction = Self.library?.makeFunction(name: vertex)
        plan.fragmentFunction = Self.library?.makeFunction(name: fragment)
        plan.colorAttachments[0].pixelFormat = format
        if additive {
            plan.colorAttachments[0].isBlendingEnabled = true
            plan.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            plan.colorAttachments[0].destinationRGBBlendFactor = .one
        }
        return try? Self.device?.makeRenderPipelineState(descriptor: plan)
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    func choose(_ scene: Int) {
        from = to
        to = (scene + MilkdropScene.all.count) % MilkdropScene.all.count
        blend = 0
        sceneAge = 0
    }

    private func listen(_ step: Float) {
        let levels = app.spectrum.levels
        func level(_ range: Range<Int>) -> Float { levels[range].reduce(0, +) / Float(range.count) }
        bass = level(0..<4)
        mid = level(6..<12)
        treble = level(13..<20)
        average += (bass - average) * min(1, step * 1.5)
        beat = max(0, beat - step * 3)
        if bass > average * 1.12 + 0.02, beat < 0.3 {
            beat = 1
            if sceneAge > 22, app.status == .playing, app.skinVisual == nil {
                app.chooseScene(Int.random(in: 1..<MilkdropScene.all.count) + to, announce: false)
            }
        }
    }

    @objc private func frame(_ link: CADisplayLink) {
        guard !isHidden, window?.occlusionState.contains(.visible) == true, let commands, let warp, let draw, let show
        else { return }
        let step = Float(min(0.05, max(0.001, link.timestamp - last)))
        last = link.timestamp
        time += step
        sceneAge += Double(step)
        blend = min(1, blend + step / 2.5)
        listen(step)
        guard app.skinVisual == nil else {
            skinFrame(commands, step)
            return
        }
        let pixels = convertToBacking(bounds).size
        let size = CGSize(width: max(16, pixels.width.rounded()), height: max(16, pixels.height.rounded()))
        if metal.drawableSize != size { metal.drawableSize = size }
        // Feedback this soft gains nothing from more than about 1600 pixels across.
        let shrink = min(1, 1600 / size.width)
        let wide = Int(size.width * shrink), tall = Int(size.height * shrink)
        if canvases.first?.width != wide || canvases.first?.height != tall {
            let plan = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float, width: wide, height: tall, mipmapped: false)
            plan.usage = [.renderTarget, .shaderRead]
            plan.storageMode = .private
            canvases = (0..<2).compactMap { _ in Self.device?.makeTexture(descriptor: plan) }
            guard canvases.count == 2, let buffer = commands.makeCommandBuffer() else { return }
            for canvas in canvases { encoder(buffer, canvas, clear: true)?.endEncoding() }
            buffer.commit()
        }
        guard canvases.count == 2, let drawable = metal.nextDrawable(), let buffer = commands.makeCommandBuffer()
        else { return }
        let aspect = Float(wide) / Float(tall)
        let ease = blend * blend * (3 - 2 * blend)
        var uniforms =
            [SIMD4<Float>(time, aspect, bass, mid), SIMD4<Float>(treble, ease, beat, step)]
            + MilkdropScene.all[from].values + MilkdropScene.all[to].values
        let length = MemoryLayout<SIMD4<Float>>.stride * uniforms.count
        if let pass = encoder(buffer, canvases[1], clear: false) {
            pass.setRenderPipelineState(warp)
            pass.setFragmentTexture(canvases[0], index: 0)
            pass.setFragmentBytes(&uniforms, length: length, index: 0)
            pass.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            pass.setRenderPipelineState(draw)
            let strengths: [Float] = from == to ? [0, 1] : [1 - ease, ease]
            for (scene, strength) in zip([from, to], strengths) where strength > 0.01 {
                for line in lines(MilkdropScene.all[scene], aspect: aspect, strength: strength, pixel: 2 / Float(tall)) {
                    guard let bytes = Self.device?.makeBuffer(
                        bytes: line, length: MemoryLayout<Vertex>.stride * line.count, options: .storageModeShared)
                    else { continue }
                    pass.setVertexBuffer(bytes, offset: 0, index: 0)
                    pass.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: line.count)
                }
            }
            pass.endEncoding()
        }
        if let pass = encoder(buffer, drawable.texture, clear: false) {
            pass.setRenderPipelineState(show)
            pass.setFragmentTexture(canvases[1], index: 0)
            pass.setFragmentBytes(&uniforms, length: length, index: 0)
            pass.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            pass.endEncoding()
        }
        buffer.present(drawable)
        buffer.commit()
        canvases.swapAt(0, 1)
    }
    private func skinFrame(_ commands: MTLCommandQueue, _ step: Float) {
        guard let visual = app.skinVisual, case .success(let shader) = SkinShader.load(visual), !shader.isBroken else {
            return
        }
        let pixels = convertToBacking(bounds).size
        let size = CGSize(width: max(16, pixels.width.rounded()), height: max(16, pixels.height.rounded()))
        if metal.drawableSize != size { metal.drawableSize = size }
        let shrink = min(1, 1600 / size.width)
        let wide = Int(size.width * shrink), tall = Int(size.height * shrink)
        if canvases.first?.width != wide || canvases.first?.height != tall || shown != visual.source {
            let plan = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float, width: wide, height: tall, mipmapped: false)
            plan.usage = [.renderTarget, .shaderRead]
            plan.storageMode = .private
            canvases = (0..<2).compactMap { _ in Self.device?.makeTexture(descriptor: plan) }
            shown = visual.source
            guard canvases.count == 2, let buffer = commands.makeCommandBuffer() else { return }
            for canvas in canvases { encoder(buffer, canvas, clear: true)?.endEncoding() }
            buffer.commit()
        }
        guard canvases.count == 2, let drawable = metal.nextDrawable(), let buffer = commands.makeCommandBuffer()
        else { return }
        let moment = SkinShader.Moment(time: time, step: step, beat: beat, bass: bass, mid: mid, treble: treble)
        shader.encode(buffer, moment, canvases: canvases, to: drawable.texture)
        buffer.addCompletedHandler { done in
            guard done.error != nil else { return }
            DispatchQueue.main.async {
                shader.fail()
                app.flash("Skin: " + visual.file + " takes too long to draw", seconds: 8)
            }
        }
        buffer.present(drawable)
        buffer.commit()
        canvases.swapAt(0, 1)
    }
    private func encoder(_ buffer: MTLCommandBuffer, _ target: MTLTexture, clear: Bool) -> MTLRenderCommandEncoder? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = clear ? .clear : .dontCare
        pass.colorAttachments[0].storeAction = .store
        return buffer.makeRenderCommandEncoder(descriptor: pass)
    }

    private func lines(_ scene: MilkdropScene, aspect: Float, strength: Float, pixel: Float) -> [[Vertex]] {
        let count = 256
        let (left, right) = (app.spectrum.left, app.spectrum.right)
        let playing = app.spectrum.measured
        func sample(_ data: [Float], _ i: Int) -> Float {
            guard playing else { return 0 }
            let at = data.count - count * 3 + i * 3
            return max(-1, min(1, (data[at] + data[at + 1] + data[at + 2]) * 0.5))
        }
        let size = scene.size * (1 + bass * 0.35)
        var shapes: [[SIMD2<Float>]] = []
        switch scene.wave {
        case .circle:
            shapes = [
                (0...count).map { i in
                    let k = i % count
                    // Fade the end of the wave into its beginning so the circle closes.
                    let mix = max(0, Float(k - count + 40) / 40)
                    let value = sample(left, k) * (1 - mix) + sample(left, 0) * mix
                    let angle = Float(k) / Float(count) * 2 * .pi + time * 0.3
                    return SIMD2(cos(angle), sin(angle)) * (size + value * 0.22)
                }
            ]
        case .scope, .twin:
            let channels: [[Float]] = scene.wave == .twin ? [left, right] : [left]
            for (n, data) in channels.enumerated() {
                let base = scene.wave == .twin ? (n == 0 ? 0.28 : -0.28) : 0.12 * sin(time * 0.4)
                shapes.append(
                    (0..<count).map { i in
                        let x = Float(i) / Float(count - 1) * 2 - 1
                        return SIMD2(x * aspect * 1.05, base + sample(data, i) * size * 1.5 * (1 - x * x * 0.5))
                    })
            }
        case .stereo:
            shapes = [
                (0..<count).map { i in
                    let l = sample(left, i), r = sample(right, i)
                    let swing = SIMD2(cos(time * 0.7 + Float(i) * 0.012), sin(time * 0.9 + Float(i) * 0.012))
                    return SIMD2(l, r) * size * 1.7 + swing * 0.2
                }
            ]
        case .burst:
            shapes = (0..<20).map { band in
                let angle = Float(band) / 20 * 2 * .pi + time * 0.25
                let way = SIMD2(cos(angle), sin(angle))
                return [way * size * 0.5, way * (size * 0.5 + app.spectrum.levels[band] * size * 1.8)]
            }
        case .spiral:
            shapes = [
                (0..<count).map { i in
                    let k = Float(i) / Float(count)
                    let angle = k * 6 * .pi - time * 0.8
                    return SIMD2(cos(angle), sin(angle)) * (k * size * 1.6 + sample(left, i) * 0.12)
                }
            ]
        case .polygon:
            shapes = (0..<3).map { n in
                let sides = 3 + (Int(time / 6) + n) % 4
                let reach = size * (0.5 + 0.35 * Float(n)) * (1 + beat * 0.3)
                return (0...sides).map { i in
                    let angle = Float(i) / Float(sides) * 2 * .pi + time * (n % 2 == 0 ? 0.5 : -0.7)
                    return SIMD2(cos(angle), sin(angle)) * reach
                }
            }
        }
        let energy = playing ? 0.35 + 0.65 * min(1, bass + mid * 0.5) : 0.18
        return shapes.map { points in
            let width = pixel * (3 + beat * 3)
            return points.indices.flatMap { i -> [Vertex] in
                let ahead = points[min(points.count - 1, i + 1)] - points[max(0, i - 1)]
                let length = max(0.0001, (ahead * ahead).sum().squareRoot())
                let side = SIMD2(-ahead.y, ahead.x) / length * width
                let k = Float(i) / Float(max(1, points.count - 1))
                let hue = scene.hue + scene.spread * (sin(k * .pi * 2 + time * 0.5) * 0.5 + 0.25 * sin(time * 0.21))
                let color = Self.color(hue, scene.saturation, 1)
                let paint = SIMD4(color.x, color.y, color.z, energy * strength)
                func vertex(_ point: SIMD2<Float>, _ edge: Float) -> Vertex {
                    Vertex(place: SIMD4(point.x / aspect, point.y, edge, 0), color: paint)
                }
                return [vertex(points[i] + side, 1), vertex(points[i] - side, -1)]
            }
        }
    }
    private static func color(_ hue: Float, _ saturation: Float, _ value: Float) -> SIMD3<Float> {
        let base = SIMD3<Float>(hue, hue + 2.0 / 3, hue + 1.0 / 3)
        let wheel = SIMD3<Float>(
            abs((base.x - floor(base.x)) * 6 - 3) - 1, abs((base.y - floor(base.y)) * 6 - 3) - 1,
            abs((base.z - floor(base.z)) * 6 - 3) - 1
        ).clamped(lowerBound: .zero, upperBound: .one)
        return value * (SIMD3<Float>.one * (1 - saturation) + wheel * saturation)
    }

    private static let shader = """
        #include <metal_stdlib>
        using namespace metal;
        struct Scene { float4 a, b, c, d; };
        struct Frame { float4 time, more; Scene from, to; };
        struct Point { float4 place [[position]]; float2 uv; };
        struct Vertex { float4 place, color; };
        struct Ink { float4 place [[position]]; float4 color; float edge; };
        constexpr sampler soft(filter::linear, address::mirrored_repeat);

        vertex Point fullscreen(uint i [[vertex_id]]) {
            float2 uv = float2((i << 1) & 2, i & 2);
            return { float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1), uv };
        }
        float2 moved(float2 uv, constant Scene &s, constant Frame &f) {
            float2 shape = float2(f.time.y, 1);
            float2 p = (uv - 0.5) * shape;
            float r = length(p), angle = atan2(p.y, p.x), t = f.time.x, k = f.more.w * 60;
            float zoom = 1 + (s.a.x - 1 + 0.010 * f.time.z + 0.010 * f.more.z) * k;
            float turn = s.a.y * k, amount = s.b.w * k;
            int motion = int(s.b.z + 0.5);
            if (motion == 1) turn += amount * 0.014 * (0.7 - r);
            if (motion == 2) zoom += amount * 0.022 * (r - 0.28);
            if (motion == 3) zoom += amount * 0.010 * sin(r * 26 - t * 3.2);
            if (motion == 4) p += amount * 0.0032 * float2(sin(p.y * 7 + t * 0.9), cos(p.x * 7 - t * 0.7));
            if (motion == 5) turn += amount * 0.010 * sin(angle * 5 + t * 0.6);
            p /= max(zoom, 0.5);
            float c = cos(turn), n = sin(turn);
            p = float2(c * p.x - n * p.y, n * p.x + c * p.y);
            float w = s.a.z * k * 0.0024 * (0.6 + f.time.w), q = s.a.w, u = t * s.b.x;
            p.x += w * (sin(u * 0.333 + q * (p.x * 5.8 - p.y * 4.3)) + cos(u * 0.753 - q * (p.x * 3.5 + p.y * 5.1)));
            p.y += w * (cos(u * 0.375 - q * (p.x * 4.7 + p.y * 3.9)) + sin(u * 0.825 + q * (p.x * 4.1 - p.y * 5.4)));
            p += s.d.yz * k * 0.0016;
            return p / shape + 0.5;
        }
        fragment float4 warp(Point in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> old [[texture(0)]]) {
            float2 uv = mix(moved(in.uv, f.from, f), moved(in.uv, f.to, f), f.more.y);
            float keep = pow(mix(f.from.b.y, f.to.b.y, f.more.y), f.more.w * 60);
            float3 color = old.sample(soft, uv).rgb * keep - 0.0012;
            return float4(clamp(color, 0.0, 6.0), 1);
        }
        vertex Ink waveVertex(uint i [[vertex_id]], constant Vertex *points [[buffer(0)]]) {
            return { float4(points[i].place.xy, 0, 1), points[i].color, points[i].place.z };
        }
        fragment float4 waveFragment(Ink in [[stage_in]]) {
            float a = 1 - abs(in.edge);
            return float4(in.color.rgb, in.color.a * a * a * (3 - 2 * a));
        }
        float3 look(float2 uv, constant Scene &s, constant Frame &f, texture2d<float> art) {
            float2 shape = float2(f.time.y, 1), p = (uv - 0.5) * shape;
            if (s.d.x > 1) {
                float part = 6.2831853 / s.d.x, angle = atan2(p.y, p.x) + f.time.x * 0.05;
                angle = abs(fract(angle / part) - 0.5) * part;
                p = length(p) * float2(cos(angle), sin(angle));
            }
            float2 at = p / shape + 0.5;
            float3 color = art.sample(soft, at).rgb;
            if (s.c.w > 0) color = mix(color, art.sample(soft, float2(1 - at.x, at.y) * 0.5 + 0.25).rgb, s.c.w);
            return 1 - exp(-color * s.d.w * (1 + 0.35 * f.more.z));
        }
        fragment float4 show(Point in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
            float3 color = mix(look(in.uv, f.from, f, art), look(in.uv, f.to, f, art), f.more.y);
            float2 p = in.uv - 0.5;
            color *= 1 - dot(p, p) * 0.7;
            float grain = fract(sin(dot(in.place.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
            return float4(color + grain / 255, 1);
        }
        """
}
