import Foundation

// AVFoundation reads every fragment of a fragmented MP4 before it plays, and YouTube slows a request for
// a whole long file to about twice its playing speed. Ranges of a few megabytes arrive at full speed, so
// the file is fetched in pieces and played from disk.
enum AudioFeed {
    struct Refused: Error {}
    private static let piece = 4 << 20
    private static let limit = 512 << 20
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Streams", isDirectory: true)

    static func file(of url: URL) async throws -> URL {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        @Sendable func fetch(_ index: Int) async throws -> (data: Data, total: Int) {
            var request = URLRequest(url: url, timeoutInterval: 30)
            request.setValue(YouTubeMusic.agent, forHTTPHeaderField: "User-Agent")
            request.setValue("bytes=\(index * piece)-\((index + 1) * piece - 1)", forHTTPHeaderField: "Range")
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            if http?.statusCode == 403 { throw Refused() }
            guard http?.statusCode == 206,
                let total = http?.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last
                    .flatMap({ Int($0) }),
                data.count == min(piece, total - index * piece)
            else { throw URLError(.badServerResponse) }
            return (data, total)
        }
        let first = try await fetch(0)
        guard first.total <= limit else { throw URLError(.dataLengthExceedsMaximum) }
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            try first.data.write(to: file)
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try await withThrowingTaskGroup(of: (Int, Data).self) { group in
                var next = 1
                func start() {
                    guard next * piece < first.total else { return }
                    let index = next
                    next += 1
                    group.addTask { (index, try await fetch(index).data) }
                }
                for _ in 0..<4 { start() }
                for try await (index, data) in group {
                    try handle.seek(toOffset: UInt64(index * piece))
                    try handle.write(contentsOf: data)
                    start()
                }
            }
        } catch {
            try? files.removeItem(at: file)
            throw error
        }
        return file
    }
}
