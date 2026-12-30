import AppKit
import CryptoKit

// Old skins redrawn in 3D ahead of time. Each is named after the checksum of the .wsz file it was made from.
enum SkinDirectory {
    static let address = URL(string: "https://raw.githubusercontent.com/peiris/winamp-skins/main/skins/")!

    static func address(of skin: Data) -> URL {
        let name = Insecure.MD5.hash(data: skin).map { String(format: "%02x", $0) }.joined()
        return address.appendingPathComponent(String(name.prefix(2))).appendingPathComponent(
            name + "." + ClassicSkin.largeType)
    }

    // Returns nothing when this skin has not been redrawn or there is no connection.
    static func download(_ skin: URL, to folder: URL, progress: @escaping (Double) -> Void) -> URL? {
        guard skin.isRegularFile, let size = try? skin.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= SkinArchive.limit, let data = try? Data(contentsOf: skin)
        else { return nil }
        let name = skin.deletingPathExtension().lastPathComponent + "." + ClassicSkin.largeType
        let target = folder.appendingPathComponent(name)
        var request = URLRequest(url: address(of: data))
        request.timeoutInterval = 10
        let done = DispatchSemaphore(value: 0)
        var isSaved = false
        let task = URLSession.shared.downloadTask(with: request) { file, response, _ in
            if let file, (response as? HTTPURLResponse)?.statusCode == 200 {
                isSaved = (try? FileManager.default.moveItem(at: file, to: target)) != nil
            }
            done.signal()
        }
        let watch = task.progress.observe(\.fractionCompleted) { value, _ in progress(value.fractionCompleted) }
        defer { watch.invalidate() }
        task.resume()
        done.wait()
        return isSaved ? target : nil
    }
}

final class SkinProgress: DialogSurface {
    private let name: String
    private var step: String
    private var share = 0.0

    init(_ name: String, step: String) {
        self.name = name
        self.step = step
        super.init("Install Skin", size: NSSize(width: 380, height: 130), primary: "Hide", secondary: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ step: String, _ share: Double) {
        self.step = step
        self.share = min(1, max(0, share))
        needsDisplay = true
    }
    override func paintContent() {
        label(name, R(17, 31, w - 34, 18), 14.5, .caseInk, bold: true, as: "message")
        label(step, R(17, 51, w - 34, 16), 12.5, .caseInk, as: "status")
        let bar = R(17, 74, w - 34, 10)
        groove(bar, "progress", fillTo: bar.minX + 1 + (bar.width - 2) * share)
    }
}
