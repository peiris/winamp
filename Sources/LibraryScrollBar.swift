import AppKit

// Positions are in the caller's units (rows for lists, points for text).
struct LibraryScrollBar {
    static let width: CGFloat = 14
    let viewport: R
    let page: CGFloat
    let maximum: CGFloat
    let position: CGFloat

    private var track: R {
        R(viewport.maxX, viewport.minY + Self.width, Self.width, viewport.height - 2 * Self.width)
    }
    var thumb: R {
        let length = max(Self.width, track.height * page / max(1, page + maximum))
        let y = track.minY + (track.height - length) * position / max(1, maximum)
        return R(track.minX, y, Self.width, length)
    }
    func draw(in view: Surface) {
        fill(track, NSColor(0x142854, .list))
        view.button("up", "", R(track.minX, viewport.minY, Self.width, Self.width), enabled: position > 0)
        view.button(
            "down", "", R(track.minX, track.maxY, Self.width, Self.width), enabled: position < maximum)
        if maximum > 0 { view.hit("scroll", track) }
        view.button("thumb", "", thumb, enabled: maximum > 0)
        if maximum > 0 && thumb.height >= 18 {
            for delta: CGFloat in [-2.5, 0, 2.5] {
                let y = thumb.midY + delta
                line(thumb.minX + 4, y, thumb.maxX - 4, y, NSColor(0x7e879b), 0.75)
                line(thumb.minX + 4, y + 0.8, thumb.maxX - 4, y + 0.8, NSColor(0xf7f8fb), 0.75)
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
