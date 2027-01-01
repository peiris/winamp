import Foundation

// Collects a reply from a server and stops when it grows past what was asked for.
final class Download: NSObject, URLSessionDataDelegate {
    private let limit: Int
    private let file: FileHandle?
    private var data = Data()
    private var count = 0
    private var problem: Error?
    private var follows: (URL) -> Bool = { _ in true }
    private var done: CheckedContinuation<(Data, HTTPURLResponse), Error>?

    private init(_ limit: Int, _ file: FileHandle?) {
        self.limit = limit
        self.file = file
    }

    static func data(from url: URL, limit: Int) async throws -> Data {
        let (data, response) = try await run(URLRequest(url: url, timeoutInterval: 30), limit: limit)
        guard response.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
    static func run(
        _ request: URLRequest, in session: URLSession = .shared, limit: Int, to file: FileHandle? = nil,
        follows: ((URL) -> Bool)? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url.flatMap(secure) else { throw URLError(.unsupportedURL) }
        var request = request
        request.url = url
        let download = Download(limit, file)
        if let follows { download.follows = follows }
        let task = session.dataTask(with: request)
        task.delegate = download
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                download.done = $0
                task.resume()
            }
        } onCancel: { task.cancel() }
    }
    private static func secure(_ url: URL) -> URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
            let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme)
        else { return nil }
        if scheme == "http" {
            parts.scheme = "https"
            if parts.port == 80 { parts.port = nil }
        }
        return parts.url
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(request.url.map(follows) == true ? request : nil)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive part: Data) {
        guard problem == nil else { return }
        count += part.count
        do {
            guard count <= limit else { throw URLError(.dataLengthExceedsMaximum) }
            if let file { try file.write(contentsOf: part) } else { data.append(part) }
        } catch {
            problem = error
            dataTask.cancel()
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = problem ?? error {
            done?.resume(throwing: error)
        } else if let response = task.response as? HTTPURLResponse {
            done?.resume(returning: (data, response))
        } else {
            done?.resume(throwing: URLError(.badServerResponse))
        }
        done = nil
    }
}
