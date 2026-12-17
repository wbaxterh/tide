import Foundation

struct HttpModule: TideModule {
    func call(_ method: String, _ args: [String: Any], _ reply: @escaping (Any) -> Void) throws {
        throw TideFailure("Use http.request as a subscription")
    }

    func listen(_ method: String, _ args: [String: Any], _ emit: @escaping (Any) -> Void) throws -> () -> Void {
        guard method == "request", let address = args["url"] as? String,
              let url = URL(string: address), url.host != nil,
              url.scheme == "https" || (url.scheme == "http" && url.host == "127.0.0.1"),
              let verb = args["method"] as? String,
              ["GET", "POST", "PUT", "PATCH", "DELETE"].contains(verb),
              let timeout = args["timeout"] as? NSNumber,
              let headers = args["headers"] as? [String: String] else {
            emit(["error": "Invalid request"])
            return {}
        }
        var request = URLRequest(url: url)
        request.httpMethod = verb
        request.allHTTPHeaderFields = headers
        if let encoded = args["body"] as? String {
            guard verb != "GET", let body = Data(base64Encoded: encoded) else {
                emit(["error": "Invalid request"])
                return {}
            }
            request.httpBody = body
        }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = timeout.doubleValue / 1000
        config.timeoutIntervalForResource = config.timeoutIntervalForRequest
        let session = URLSession(configuration: config, delegate: Download(emit), delegateQueue: nil)
        session.dataTask(with: request).resume()
        return { session.invalidateAndCancel() }
    }
}

/// A private serial URLSession delegate per subscription. Limit decoded
/// bytes as they arrive, even when Content-Length is missing or compressed.
private final class Download: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let emit: (Any) -> Void
    private var data = Data()
    private var tooLarge = false

    init(_ emit: @escaping (Any) -> Void) { self.emit = emit }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        if data.count + chunk.count > 1_048_576 {
            tooLarge = true
            dataTask.cancel()
        } else {
            data.append(chunk)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session.finishTasksAndInvalidate() }
        if tooLarge {
            emit(["error": "Response too large"])
        } else if let error {
            let code = (error as? URLError)?.code
            if code != .cancelled { emit(["error": code == .timedOut ? "Timeout" : "Network error"]) }
        } else if let response = task.response as? HTTPURLResponse {
            emit(["status": response.statusCode, "body": data.base64EncodedString()] as [String: Any])
        } else {
            emit(["error": "Network error"])
        }
    }
}
