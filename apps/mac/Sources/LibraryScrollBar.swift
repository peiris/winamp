import AppKit

// Positions are in the caller's units (rows for lists, points for text).
struct LibraryScrollBar {
    static let width: CGFloat = 17
    let viewport: R
    let page: CGFloat
    let maximum: CGFloat
    let position: CGFloat
    var width = Self.width
    var arrows = true
    private var cap: CGFloat { arrows ? width : 0 }

    private var track: R {
        R(viewport.maxX, viewport.minY + cap, width, viewport.height - 2 * cap)
    }
    var thumb: R {
        let length =
            SkinTheme.current.art["scrollKey.thumb"]?.handleLength(width: width)
            ?? max(max(8, width), track.height * page / max(1, page + maximum))
        let y = track.minY + (track.height - length) * position / max(1, maximum)
        return R(track.minX, y, width, length)
    }
    func draw(in view: Surface) {
        guard width > 0 else { return }
        if SkinTheme.current.paint("scrollTrack", in: track, colors: [.list]) == .none {
            fill(track, NSColor(0x142854, .list))
        }
        if arrows {
            view.button("up", "", R(track.minX, viewport.minY, width, width), enabled: position > 0)
            view.button(
                "down", "", R(track.minX, track.maxY, width, width), enabled: position < maximum)
        }
        if maximum > 0 { view.hit("scroll", track) }
        let art = view.button("thumb", "", thumb, enabled: maximum > 0)
        if art != .own && maximum > 0 && thumb.height >= 22 && !SkinTheme.current.hasArt(for: "scrollKey.thumb") {
            icon("thumb", P(x: thumb.midX, y: thumb.midY), 10) {
                for delta: CGFloat in [-3.0, 0, 3.0] {
                    let y = thumb.midY + delta
                    line(thumb.minX + 5, y, thumb.maxX - 5, y, NSColor(0x7e879b), 0.75)
                    line(thumb.minX + 5, y + 0.8, thumb.maxX - 5, y + 0.8, NSColor(0xf7f8fb), 0.75)
                }
            }
        }
    }
    func pageTarget(at y: CGFloat) -> CGFloat {
        min(maximum, max(0, position + (y < thumb.minY ? -page : page)))
    }
    func dragTarget(at y: CGFloat, grab: CGFloat) -> CGFloat {
        let distance = max(1, track.height - thumb.height)
        return min(maximum, max(0, (y - track.minY - grab) * maximum / distance))
    }
}
