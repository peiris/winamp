import AppKit

struct SkinMark {
    let art: String?
    let rect: R
    let colors: [SkinPart]
    var title: String { art ?? colors.first?.entry.name ?? "" }
}

// Lets someone click a part of the player and hand its skin name to an agent.
final class SkinInspector {
    private(set) var isOn = false
    private weak var surface: Surface?
    private var mark: SkinMark?
    private var swallowing = false

    func toggle() {
        isOn.toggle()
        mark = nil
        redraw()
        app.flash(isOn ? "Click a part to copy its name. Esc to finish" : "Done picking", seconds: 4)
    }
    private func redraw() {
        for window in NSApp.windows { (window.contentView as? Surface)?.needsDisplay = true }
    }

    func handle(_ event: NSEvent) -> Bool {
        guard isOn else { return false }
        if event.type == .keyDown {
            guard event.keyCode == 53 else { return false }
            toggle()
            return true
        }
        if swallowing, event.type == .leftMouseUp || event.type == .leftMouseDragged {
            swallowing = event.type != .leftMouseUp
            return true
        }
        guard [.mouseMoved, .leftMouseDown].contains(event.type),
            let view = event.window?.contentView as? Surface
        else { return false }
        let point = view.point(event)
        surface?.needsDisplay = true
        surface = view
        mark = view.marks.filter { $0.rect.contains(point) }.min {
            $0.rect.width * $0.rect.height < $1.rect.width * $1.rect.height
        }
        view.needsDisplay = true
        guard event.type == .leftMouseDown, let mark, !view.target(point).hasPrefix("menu:") else {
            return false
        }
        swallowing = true
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(describe(mark, in: view), forType: .string)
        app.flash("Copied " + mark.title, seconds: 2.5)
        return true
    }

    func describe(_ mark: SkinMark, in view: Surface) -> String {
        let r = mark.rect
        func number(_ value: CGFloat) -> String { String(format: "%g", (Double(value) * 10).rounded() / 10) }
        var lines = [
            "In my Winamp for Mac skin I'm pointing at a part of the \(view.window?.title ?? "player") window, "
                + "\(number(r.width)) x \(number(r.height)) units at x \(number(r.minX)), y \(number(r.minY)) "
                + "(window \(number(view.w)) x \(number(view.h)))."
        ]
        if let art = mark.art {
            let family = art.split(separator: ".")[0]
            lines.append("Art name: \"\(art)\"" + (family == art ? "" : ", or \"\(family)\" for all of them"))
        }
        if !mark.colors.isEmpty {
            lines.append("Colors: " + mark.colors.map { "\"" + $0.entry.name + "\"" }.joined(separator: ", "))
        }
        if let folder = SkinTheme.current.folder { lines.append("Skin folder: " + folder.path.oneLine) }
        return lines.joined(separator: "\n") + "\n"
    }

    func draw(in view: Surface) {
        guard isOn, view === surface, let mark else { return }
        let accent = NSColor(srgb: 0xff2d95)
        rounded(mark.rect.insetBy(dx: 0.5, dy: 0.5), 1.5).edge(accent, 1.2)
        let font = NSFont.systemFont(ofSize: 9, weight: .semibold)
        let text = NSAttributedString(
            string: mark.title, attributes: [.font: font, .foregroundColor: NSColor.white])
        let size = text.size()
        let width = ceil(size.width) + 8
        let below = mark.rect.maxY + 2
        let y = below + 13 < view.h ? below : max(1, mark.rect.minY - 15)
        let tag = R(max(1, min(mark.rect.minX, view.w - width - 1)), min(y, view.h - 14), width, 13)
        rounded(tag, 3).paint(accent)
        text.draw(at: P(x: tag.minX + 4, y: tag.midY - size.height / 2))
    }
}
