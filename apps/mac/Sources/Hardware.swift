import AppKit
import simd

/// Cross sections of the machined parts, in points.
/// Each sample of the profile sweeps a rounded rectangle in 3D. A circle is the
/// special case where the four corner arcs share a center.
enum Hardware: Hashable {
    case transport, key, windowKey, slider, socket, bezel, channel, trim, casing, dimple, glass
    case panelKey, linkTray, linkSocket, linkCap, searchBezel
    case led(Bool)
    private struct Model: Hashable {
        let part: Hardware
        let material: SkinPart?
        let theme: UUID
        let width, height, radius: Double
        let down, hot: Bool
    }
    #if CHECKS
        static var exportMesh: ((Data, CGAffineTransform) -> Void)?
    #endif
    private static var cache = [Model: CGPDFDocument]()
    static func reset() { cache.removeAll() }

    // The name and colors a skin uses for this part.
    private func entry(_ material: SkinPart?) -> (family: String, colors: [SkinPart])? {
        switch self {
        case .transport: ("transport", [.key, .hover, .keyInk, .active])
        case .key where material == .scroll: ("scrollKey", [.scroll, .keyInk])
        case .key: ("key", [.key, .hover, .keyInk])
        case .panelKey: ("panelKey", [.key, .hover, .keyInk])
        case .linkCap: ("cap", [.key, .hover, .keyInk, .active])
        case .windowKey: ("windowKey", [.trim])
        case .slider: ("thumb", [.key, .hover])
        case .socket: ("socket", [.body])
        case .linkSocket: ("capSocket", [.body])
        case .channel: ("groove", [.body, .progress])
        case .trim: ("trim", [.trim])
        case .casing, .glass: ("casing", [])
        case .dimple: ("dimple", [.shelf])
        case .linkTray: ("tray", [.body])
        case .searchBezel: ("miniDisplay", [.display, .digits])
        case .led: ("lamp", [.led, .glow])
        case .bezel: nil
        }
    }

    @discardableResult
    func draw(
        _ rect: R, _ id: String? = nil, as family: String? = nil, radius: Double = 100, down: Bool = false,
        on: Bool = false, hot: Bool = false, off: Bool = false, sunk: Bool = false, material: SkinPart? = nil,
        state: @autoclosure () -> SkinTheme.State = [:]
    ) -> ArtMatch {
        guard rect.width > 0, rect.height > 0, let cg = NSGraphicsContext.current?.cgContext,
            cg.boundingBoxOfClipPath.intersects(rect)
        else { return .none }
        if let entry = entry(material) {
            let match = SkinTheme.current.paint(
                family ?? entry.family, id, in: rect, down: down, on: on || self == .led(true), hot: hot, off: off,
                colors: entry.colors, ink: entry.colors.contains(.keyInk) ? .keyInk : nil, state: state())
            let fittings = ["lamp", "trim", "dimple", "socket", "capSocket", "tray", "casing"]
            let isKept = match == .family && fittings.contains(entry.family) && SkinTheme.current.isScripted(entry.family)
            if match != .none && !isKept { return match }
        }
        let key = Model(
            part: self, material: material, theme: SkinTheme.current.id, width: rect.width,
            height: rect.height,
            radius: min(radius, rect.width / 2, rect.height / 2), down: down || sunk, hot: hot)
        let document: CGPDFDocument
        if let existing = Self.cache[key] {
            document = existing
        } else {
            document = model(key).document()
            if Self.cache.count >= 160 { Self.cache.removeAll(keepingCapacity: true) }
            Self.cache[key] = document
        }
        cg.saveGState()
        // The rolled edge darkens the existing case finish all the way to the rim.
        if self == .casing { cg.setBlendMode(.multiply) }
        cg.translateBy(x: rect.minX, y: rect.minY)
        // Quartz smooths the interior of a mesh but does not antialias its silhouette.
        let edge = self == .linkCap ? 0.12 : 0.28
        rounded(R(edge, edge, rect.width - 2 * edge, rect.height - 2 * edge), max(0, key.radius - edge))
            .addClip()
        #if CHECKS
            Self.exportMesh?(model(key).pdfData(), cg.ctm)
        #endif
        cg.drawPDFPage(document.page(at: 1)!)
        cg.restoreGState()
        return .none
    }

    private struct Ring {
        let inset, z, tilt: Double
        let tint: Int
        let shine: Double
        init(_ inset: Double, _ z: Double, _ tilt: Double, _ tint: Int, _ shine: Double = 0.3) {
            self.inset = inset
            self.z = z
            self.tilt = tilt * .pi / 180
            self.tint = tint
            self.shine = shine
        }
    }

    private func profile(_ m: Model) -> [Ring] {
        let half = min(m.width, m.height) / 2
        switch self {
        case .panelKey:
            let z: Double = m.down ? -0.48 : 1.13
            let face = m.down ? 0xb7c0d2 : m.hot ? 0xd7e7ff : 0xe4e7ee
            return [
                Ring(0, 0, -12, 0x414b60, 0), Ring(0.52, -0.66, -35, 0x000316, 0),
                Ring(1.09, -0.96, -10, 0x0a0d19, 0), Ring(1.25, z - 0.79, 76, 0x8a94a4, 0.32),
                Ring(1.75, z - 0.22, 48, 0xd1d6df, 0.45), Ring(2.33, z, 27, 0xf2f4f9, 0.4),
                Ring(3, z + 0.18, 16, face, 0.45), Ring(half * 0.65, z + 0.62, 8, face, 0.2),
                Ring(half, z + 0.83, 0, m.down ? 0xabb5c8 : 0xeef0f5, 0.12),
            ]
        case .searchBezel:
            // A shallow version of the player's recessed LCD for the library menu strip.
            return [
                Ring(0, 0, -8, 0xd9dfea), Ring(0.66, -0.3, -45, 0xbfc8d9),
                Ring(1.26, -0.98, -55, 0x818b9f), Ring(1.61, -1.56, -38, 0x121729, 0),
                Ring(2.38, -1.85, 0, 0x030b20, 0), Ring(2.94, -1.04, 43, 0x243860, 0.4),
                Ring(half, -0.78, 0, 0x243860, 0),
            ]
        case .linkTray:
            // A narrow highlight on the rolled lip gives way to the shadow
            // under its top edge. The floor catches more light at the bottom.
            let k = half / 12.5
            return [
                Ring(0, 0, 29, 0x8992a5, 0.15),
                Ring(1.4 * k, 0.3, 34, 0x8c95ab, 0.05),
                Ring(2.0 * k, 0.5, 39, 0xc4ccdb, 0.29),
                Ring(2.55 * k, 0.6, 53, 0xe3e8f1, 0.45),
                Ring(2.85 * k, 0.56, 22, 0xe0e5ed, 0.22),
                Ring(3.2 * k, 0.24, -18, 0xc7cdda, 0.22),
                Ring(4.1 * k, -0.6, -35, 0xc3cbda, 0.19),
                Ring(5 * k, -1.2, -31, 0xc9d0db, 0.12),
                Ring(6.4 * k, -1.56, -26, 0xcbd2df, 0.26),
                Ring(8 * k, -1.8, -28, 0xcbd2df, 0.18),
                Ring(10 * k, -2.1, -19, 0xcbd2df, 0.05),
                Ring(half, -2.28, 0, 0xcdd3df, 0),
            ]
        case .linkSocket:
            let k = min(half / 8.5, 1.2)
            return [
                Ring(0, 0, -21, 0xbec8db, 0.15),
                Ring(0.6 * k, -0.18, -36, 0xa5b0c4, 0.13),
                Ring(0.94 * k, -0.29, -39, 0x7f8aa0, 0.1),
                Ring(1.12 * k, -0.56, -35, 0x0b1022, 0),
                Ring(1.69 * k, -1.08, -19, 0x020513, 0),
                Ring(half, -1.14, 0, 0x0a0c17, 0),
            ]
        case .linkCap:
            let k = min(half / 6.5, 1.2)
            let z: Double = m.down ? -0.84 : 0.54
            let rim = m.down ? 0xa7b2c6 : m.hot ? 0xe1f2ff : 0xf3f6fc
            let face = m.down ? 0xb7c3da : m.hot ? 0xdbeaff : 0xe9edf5
            return [
                Ring(0, 0, -9, 0x808ba2, 0),
                Ring(0.42 * k, z - 0.34, -19, 0xc0c9d9, 0.18),
                Ring(0.82 * k, z, 18, 0xebeef7, 0.3),
                Ring(1.3 * k, z + 0.17, 8, rim, 0.32),
                Ring(1.85 * k, z + 0.26, -3, rim, 0.13),
                Ring(2.85 * k, z + 0.37, 6, face, 0.25),
                Ring(4.3 * k, z + 0.62, 12, face, 0.18),
                Ring(half, z + 0.78, 0, face, 0.14),
            ]
        case .windowKey:
            // Shallow square caps keep the small black legends clear of the bevel.
            let z: Double = m.down ? -0.38 : 0.86
            let face = m.down ? 0xb5becc : m.hot ? 0xe3efff : 0xe0e5ef
            return [
                Ring(0, 0, -30, 0x1f2736, 0), Ring(0.98, -0.6, -20, 0x080e1e, 0),
                Ring(1.25, z - 0.48, 58, 0x8891a2, 0.15), Ring(1.68, z, 36, 0xe5eaf2, 0.14),
                Ring(2.16, z + 0.1, 11, face, 0.12), Ring(half, z + 0.3, 0, face, 0),
            ]
        case .glass:
            return [
                Ring(0, 0, 50, 0x040c21, 0), Ring(1.02, 1.08, 35, 0x0c1832, 0.15),
                Ring(1.92, 1.56, 25, 0x263f6a, 0.22), Ring(3.72, 2.1, 13, 0x203866, 0.15),
                Ring(7.2, 2.52, 0, 0x102651, 0),
            ]
        case .casing:
            return [
                Ring(0, 0, 65, 0x252938, 0), Ring(1.02, 0.78, 38, 0x828798, 0),
                Ring(1.92, 1.32, 16, 0xe2e4ea, 0), Ring(4.2, 1.62, 0, 0xffffff, 0),
            ]
        case .dimple:
            return [
                Ring(0, 0, -8, 0xedf0f6), Ring(half * 0.25, -0.46, -40, 0xd8deea),
                Ring(half * 0.62, -0.94, -22, 0xe2e6ef), Ring(half, -1.1, 0, 0xe9ebf1),
            ]
        case .trim:
            return [
                Ring(0, 0, -25, 0x526486), Ring(0.84, -0.6, -52, 0x0c1629), Ring(1.2, -0.48, 74, 0x66758d),
                Ring(1.8, 0.38, 39, 0xa4afc3), Ring(2.46, 0.66, 18, m.hot ? 0xdee3ed : 0x9ba8bf, 0.85),
                Ring(half, 0.78, 0, m.hot ? 0xb6c0d1 : 0x6f819e),
            ]
        case .bezel:
            return [
                Ring(0, 0, -15, 0xdce2ed), Ring(0.72, -0.42, -52, 0xcad1df), Ring(1.62, -1.32, -47, 0x9099ac),
                Ring(2.04, -1.8, -55, 0x171e30), Ring(2.82, -2.4, -45, 0x06102b),
                Ring(3.12, -2.04, 62, 0x101b42), Ring(4.2, -0.96, 39, 0x263d68, 0.6),
                Ring(5.64, -0.28, 22, 0x39558c, 0.95), Ring(7.56, 0, 10, 0x314e82, 0.6),
                Ring(9.36, 0.24, 0, 0x314e84, 0),
            ]
        case .socket, .channel:
            let depth = min(half, self == .channel ? 5.4 : 3.85)
            return [
                Ring(0, 0, -8, 0xd7deea), Ring(depth * 0.2, -0.42, -45, 0xe0e5f0),
                Ring(depth * 0.52, -1.68, -53, 0xadb5c6), Ring(depth * 0.8, -2.64, -29, 0xa8b1c2),
                Ring(depth, -2.88, -5, 0xb5becf), Ring(half, -2.94, 0, 0xc0c8d6),
            ]
        case .led(let on):
            return [
                Ring(0, 0, -42, 0xd1d9e7), Ring(0.96, -0.72, -35, 0x646f85),
                Ring(1.2, -0.6, 70, on ? 0x103481 : 0x38404d),
                Ring(1.86, 0.38, 43, on ? 0x1261ed : 0x58606b, 0.8),
                Ring(2.82, 0.98, 24, on ? 0x409fff : 0x78808d, 1.7),
                Ring(half, 1.32, 0, on ? 0x97deff : 0x9aa4b2),
            ]
        case .transport:
            let z: Double = m.down ? -0.48 : 1.56
            let metal = m.down ? 0x93a0b6 : m.hot ? 0xc3dafa : 0xc6ceda
            let crown = m.down ? 0xa7b3c7 : m.hot ? 0xd4e6ff : 0xd9dee7
            return [
                Ring(0, 0, -6, 0xb7c0cf, 0),
                Ring(0.72, -0.6, -43, 0xa4adbf, 0.32),
                Ring(1.44, -1.2, -44, 0x788399, 0.38),
                Ring(2.4, -1.8, -32, 0x48516a, 0.12),
                Ring(3.1, -1.98, -15, 0x121626, 0),
                Ring(3.4, -1.8, 0, 0x131727, 0),
                Ring(3.6, z - 1.92, 74, 0x576073, 0.18),
                Ring(3.96, z - 1.04, 52, 0x929bad, 0.34),
                Ring(4.44, z - 0.31, 30, 0xc5cbd8, 0.55),
                Ring(4.92, z, 8, m.down ? 0xb9c4d7 : 0xeef1f7, 0.45),
                Ring(5.88, z + 0.22, 17, metal, 0.47),
                Ring(half * 0.46, z + 0.54, 24, metal, 0.52),
                Ring(half * 0.61, z + 1.1, 19, metal, 0.49),
                Ring(half * 0.82, z + 1.52, 11, crown, 0.4),
                Ring(half, z + 1.68, 0, crown, 0.18),
            ]
        case .key, .slider:
            let slider = self == .slider
            let rim = min(half * 0.36, slider ? 1.15 : 1.82)
            let edge = min(half * 0.31, slider ? 1.2 : 1.68)
            let travel = m.down ? -0.3 : 1.74
            let face = m.down ? 0x8a9bb6 : m.hot ? 0xd6e7ff : 0xd7dbe4
            let top = m.down ? 0xc2cbdc : m.hot ? 0xecf6ff : 0xedeff4
            var rows = [
                Ring(0, 0, -15, slider ? 0x535968 : 0xc0c8d7),
                Ring(rim * 0.32, -0.58, -46, slider ? 0x252839 : 0xa8b0bf),
                Ring(rim * 0.61, -1.2, -40, 0x444d60), Ring(rim * 0.79, -1.5, -28, 0x090e1c, 0),
                Ring(rim, -1.5, 0, 0x060918, 0),
                Ring(rim + edge * 0.07, travel - 1.26, 84, 0x4a5163, 0.6),
                Ring(rim + edge * 0.19, travel - 0.7, 70, 0x939baa, 0.7),
                Ring(rim + edge * 0.43, travel - 0.18, 45, 0xb6bece, 0.65),
                Ring(rim + edge * 0.62, travel, 27, m.down ? 0x69778e : 0xe7ecf6, 0.9),
                Ring(rim + edge * 0.82, travel + 0.1, 9, m.down ? 0x8b9ab3 : 0xf5f7fd, 0.55),
                Ring(rim + edge, travel, 19, face, 0.5),
            ]
            let crown = half - rim - edge
            let rise = crown * (slider ? 0.23 : 0.18)
            for i in 1...8 {
                let t = Double(i) / 8
                let height = travel + rise * t * (2 - t)
                let angle = atan(2 * rise * (1 - t) / crown) * 180 / Double.pi
                var tint = 0
                for shift in [0, 8, 16] {
                    let a = (face >> shift) & 255
                    let b = (top >> shift) & 255
                    tint |= (a + Int(Double(b - a) * t * (2 - t))) << shift
                }
                rows.append(
                    Ring(
                        rim + edge + crown * t, height, angle, tint,
                        0.32))
            }
            return rows
        }
    }

    private func material(for ring: Ring, in model: Model) -> SkinPart? {
        if let override = model.material { return override }
        switch self {
        case .casing, .led(false): return nil
        case .glass: return .display
        case .bezel: return ring.inset < 2.88 ? .body : .display
        case .searchBezel: return ring.inset < 2.4 ? .body : .display
        case .dimple: return .shelf
        case .led(true): return .led
        case .windowKey: return .trim
        case .transport where ring.inset < 3.36: return .body
        case .key, .slider, .panelKey, .linkCap, .transport: return model.hot ? .hover : .key
        default: return .body
        }
    }

    private func model(_ m: Model) -> QuartzMesh {
        let slices = min((QuartzMesh.widestRow - 1) / 4 - 1, max(6, Int(ceil(m.radius * 1.7))))
        var mesh = QuartzMesh(size: CGSize(width: m.width, height: m.height), columns: 4 * (slices + 1) + 1)
        let light = normalize(SIMD3<Double>(-0.46, -0.91, 0.85))
        let eye = normalize(SIMD3<Double>(0, 0.23, 1))
        let halfway = normalize(light + eye)
        let rows = profile(m)
        for row in rows {
            let theme = SkinTheme.current
            let tone = material(for: row, in: m).flatMap { theme.tone($0) }
            let tint = theme.isPreset || self == .led(false) ? row.tint : theme.rgb(row.tint)
            let base = SIMD3<Double>(
                Double(tint >> 16), Double((tint >> 8) & 255), Double(tint & 255))
            let radius = max(0, m.radius - row.inset)
            let distance = row.inset + radius
            // Upper-left softbox, broad reflected strip and narrow specular glint.
            for column in 0...4 * (slices + 1) {
                let quadrant = column / (slices + 1) % 4
                let angle = (Double(quadrant) + Double(column % (slices + 1)) / Double(slices)) * .pi / 2
                let dx = cos(angle)
                let dy = sin(angle)
                let centerX = quadrant == 0 || quadrant == 3 ? m.width - distance : distance
                let centerY = quadrant < 2 ? m.height - distance : distance
                let point = SIMD3<Double>(centerX + radius * dx, centerY + radius * dy, row.z)
                let n = SIMD3<Double>(dx * sin(row.tilt), dy * sin(row.tilt), cos(row.tilt))
                let diffuse = max(0.32, 0.705 + 0.445 * dot(n, light))
                let specular = pow(max(0, dot(n, halfway)), 42)
                let reflection = reflect(-eye, n: n)
                let strip = pow(max(0, 1 - abs(reflection.y + 0.51)), 6)
                let color =
                    base * diffuse + SIMD3<Double>(repeating: row.shine * (110 * specular + 43 * strip))
                mesh.vertex(point.x, point.y - point.z * 0.23, tone?.apply(color) ?? color)
            }
        }
        return mesh
    }
}
