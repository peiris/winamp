import AppKit

/// Quartz exposes smooth triangle meshes through PDF shading type 5. Keeping the projected
/// vertices in this form lets the window, Retina screens and PDF use the same geometry.
struct QuartzMesh {
    // Quartz leaks two row buffers on every draw of a mesh with more than 100 vertices in a row (macOS 26.5).
    static let widestRow = 100
    private var vertices = Data()
    private let size: CGSize
    private let columns: Int

    init(size: CGSize, columns: Int) {
        precondition(columns <= Self.widestRow)
        self.size = size
        self.columns = columns
    }

    mutating func vertex(_ x: Double, _ y: Double, _ color: SIMD3<Double>) {
        func coordinate(_ t: Double) -> UInt16 {
            UInt16(clamping: Int((t * 65535).rounded()))
        }
        let u = coordinate(x / size.width)
        let v = coordinate(y / size.height)
        vertices.append(UInt8(u >> 8))
        vertices.append(UInt8(truncatingIfNeeded: u))
        vertices.append(UInt8(v >> 8))
        vertices.append(UInt8(truncatingIfNeeded: v))
        for channel in 0..<3 { vertices.append(UInt8(clamping: Int(color[channel].rounded()))) }
    }

    func document() -> CGPDFDocument {
        CGPDFDocument(CGDataProvider(data: pdfData() as CFData)!)!
    }

    func pdfData() -> Data {
        precondition(vertices.count.isMultiple(of: columns * 7))
        let extent = "0 \(size.width) 0 \(size.height)"
        var pdf = Data("%PDF-1.5\n".utf8)
        var offsets = [Int]()
        func object(_ dictionary: String, stream: Data? = nil) {
            offsets.append(pdf.count)
            pdf.append(contentsOf: "\(offsets.count) 0 obj\n<< \(dictionary)".utf8)
            if let stream {
                pdf.append(contentsOf: " /Length \(stream.count) >>\nstream\n".utf8)
                pdf.append(stream)
                pdf.append(contentsOf: "\nendstream".utf8)
            } else {
                pdf.append(contentsOf: " >>".utf8)
            }
            pdf.append(contentsOf: "\nendobj\n".utf8)
        }
        object("/Type /Catalog /Pages 2 0 R")
        object("/Type /Pages /Count 1 /Kids [3 0 R]")
        object(
            "/Type /Page /Parent 2 0 R /MediaBox [0 0 \(size.width) \(size.height)] /Resources << /Shading << /M 5 0 R >> >> /Contents 4 0 R"
        )
        object("", stream: Data("/M sh\n".utf8))
        object(
            "/ShadingType 5 /ColorSpace /DeviceRGB /BitsPerCoordinate 16 /BitsPerComponent 8 /VerticesPerRow \(columns) /Decode [\(extent) 0 1 0 1 0 1]",
            stream: vertices)
        let xref = pdf.count
        let count = offsets.count + 1
        pdf.append(contentsOf: "xref\n0 \(count)\n0000000000 65535 f \n".utf8)
        for offset in offsets { pdf.append(contentsOf: String(format: "%010d 00000 n \n", offset).utf8) }
        pdf.append(contentsOf: "trailer << /Size \(count) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n".utf8)
        return pdf
    }
}
