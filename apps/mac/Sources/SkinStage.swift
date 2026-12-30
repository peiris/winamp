import AppKit
import ImageIO
import Metal

final class SkinPicture {
    static let largest = 2048
    let image: CGImage
    private(set) lazy var texture = SkinPicture.texture(image)

    init(_ data: Data) throws {
        guard let file = CGImageSourceCreateWithData(data as CFData, nil),
            let info = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
            let width = info[kCGImagePropertyPixelWidth] as? Int, let height = info[kCGImagePropertyPixelHeight] as? Int
        else { throw SkinError("is not a readable image") }
        guard SkinFile.fits(width, height) else { throw SkinError("has too many pixels") }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(Self.largest, max(width, height)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(file, 0, options as CFDictionary) else {
            throw SkinError("is not a readable image")
        }
        self.image = image
    }
    static func texture(_ image: CGImage) -> MTLTexture? {
        let shrink = min(1, Double(largest) / Double(max(image.width, image.height)))
        let width = max(1, Int(Double(image.width) * shrink)), height = max(1, Int(Double(image.height) * shrink))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        guard let bytes = context.data, let texture = SkinShader.device?.makeTexture(descriptor: plan) else { return nil }
        texture.replace(
            region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: width * 4)
        return texture
    }
}

final class SkinStage {
    static let rows = 512
    static let rate: Float = 40
    private static var icon: MTLTexture?
    private static let blank: MTLTexture? = {
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        let texture = SkinShader.device?.makeTexture(descriptor: plan)
        texture?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt32(0)], bytesPerRow: 4)
        return texture
    }()
    private(set) var canvases: [MTLTexture] = []
    private(set) var history: MTLTexture?
    private var depths: [MTLTexture] = []
    private var shown = ""
    private var row = 0
    private var wait: Float = 0
    private var picture: (image: NSImage, texture: MTLTexture)?
    var newest: Float { Float(row) + wait * Self.rate }
    var hasCover: Bool { picture != nil }
    var cover: MTLTexture? { picture?.texture ?? Self.icon }

    private static func target(_ format: MTLPixelFormat, _ width: Int, _ height: Int, _ usage: MTLTextureUsage) -> MTLTexture? {
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: width, height: height, mipmapped: false)
        plan.usage = usage
        plan.storageMode = .private
        return SkinShader.device?.makeTexture(descriptor: plan)
    }
    func prepare(_ visual: SkinVisualizer, _ width: Int, _ height: Int, _ commands: MTLCommandQueue) -> Bool {
        if history == nil {
            let plan = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Snorm, width: Spectrum.detail, height: Self.rows, mipmapped: false)
            history = SkinShader.device?.makeTexture(descriptor: plan)
            let empty = [Int16](repeating: 0, count: Spectrum.detail * Self.rows * 4)
            history?.replace(
                region: MTLRegionMake2D(0, 0, Spectrum.detail, Self.rows), mipmapLevel: 0, withBytes: empty,
                bytesPerRow: Spectrum.detail * 8)
        }
        if Self.icon == nil, let image = NSApp.applicationIconImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            Self.icon = SkinPicture.texture(image)
        }
        let art = app.current.flatMap { app.catalog.art($0) }
        if art !== picture?.image {
            picture = art.flatMap { art in
                art.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap(SkinPicture.texture).map { (art, $0) }
            }
        }
        guard canvases.count != 2 || canvases[0].width != width || canvases[0].height != height || shown != visual.key
        else { return history != nil }
        canvases = (0..<2).compactMap { _ in Self.target(.rgba16Float, width, height, [.renderTarget, .shaderRead]) }
        shown = visual.key
        guard canvases.count == 2, let buffer = commands.makeCommandBuffer() else { return false }
        for canvas in canvases {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = canvas
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[0].storeAction = .store
            buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        }
        buffer.commit()
        return history != nil
    }
    func swap() { canvases.swapAt(0, 1) }
    func depth(for target: MTLTexture) -> MTLTexture? {
        if let found = depths.first(where: { $0.width == target.width && $0.height == target.height }) { return found }
        guard let made = Self.target(.depth32Float, target.width, target.height, .renderTarget) else { return nil }
        depths = depths.suffix(1) + [made]
        return made
    }
    func textures(_ visual: SkinVisualizer) -> [MTLTexture?] {
        [history, cover ?? Self.blank]
            + (0..<4).map { visual.images.indices.contains($0) ? visual.images[$0].texture ?? Self.blank : Self.blank }
    }
    func listen(_ step: Float, song: ((Int, Int) -> Float)? = nil) {
        wait += step
        while wait >= 1 / Self.rate {
            wait -= 1 / Self.rate
            row = (row + 1) % Self.rows
            let meter = app.spectrum
            var values = [Int16](repeating: 0, count: Spectrum.detail * 4)
            for i in 0..<Spectrum.detail {
                values[i * 4] = Int16((song?(i, 0) ?? meter.fine[0][i]) * 32767)
                values[i * 4 + 1] = Int16((song?(i, 1) ?? meter.fine[1][i]) * 32767)
                values[i * 4 + 2] = Int16(meter.sides[0][i] * 32767)
                values[i * 4 + 3] = Int16(meter.sides[1][i] * 32767)
            }
            history?.replace(
                region: MTLRegionMake2D(0, row, Spectrum.detail, 1), mipmapLevel: 0, withBytes: values,
                bytesPerRow: Spectrum.detail * 8)
        }
    }
}
