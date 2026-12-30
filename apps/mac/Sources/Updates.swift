import AppKit
import Sparkle

final class Updates: NSObject, SPUStandardUserDriverDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    var canCheck: Bool { controller.updater.canCheckForUpdates }

    func start() { controller.startUpdater() }
    func check() { controller.checkForUpdates(nil) }

    // Sparkle loads the window after this call when someone asked for the check, and before it otherwise.
    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        DispatchQueue.main.async { self.spaceWindow() }
    }

    private func spaceWindow() {
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "SUUpdateAlert" }),
            let stack = window.contentView?.subviews.lazy.compactMap({ $0 as? NSStackView }).first,
            let title = stack.arrangedSubviews.first
        else { return }
        let margin: CGFloat = 20
        // The icon's artwork is 52 points wide in its 64 point image.
        let iconEdge: CGFloat = 6
        for view in stack.arrangedSubviews.dropLast() { stack.setCustomSpacing(margin, after: view) }
        stack.setCustomSpacing(margin - iconEdge, after: title)
        title.constraints.first { $0.firstItem is NSImageView && $0.firstAttribute == .leading && $0.secondItem === title }?
            .constant = margin - iconEdge
        window.layoutIfNeeded()
    }
}
