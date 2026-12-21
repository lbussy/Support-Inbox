import Foundation
import IntakeSecurity
import IntakePersistence

struct Reply: Sendable {
    let status: Int
    let body: Data
    var result: String?
}

protocol HTTP: Sendable {
    func send(_ request: URLRequest, limit: Int) async throws -> Reply
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// Only explicit PIN operations can reach the network.
struct HTTPS: HTTP {
    func send(_ request: URLRequest, limit: Int) async throws -> Reply {
        guard let url = request.url, url.scheme == "https", request.httpMethod == "POST",
              url.port == nil, url.user == nil, url.password == nil, url.query == nil,
              url.fragment == nil, url.host == "support.wsprrypi.net",
              ["create", "status", "revoke"].contains(where: { url.absoluteString == "https://support.wsprrypi.net/v1/invitations/" + $0 })
        else { throw SyncError.invalid }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 180
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, response.url == url else { throw SyncError.invalid }
            let ceiling = [200, 201].contains(http.statusCode) ? limit : 16384
            guard response.expectedContentLength <= ceiling else { throw SyncError.limit }
            var data = Data()
            for try await byte in bytes {
                guard data.count < ceiling else { throw SyncError.limit }
                data.append(byte)
            }
            return Reply(status: http.statusCode, body: data)
        } catch let e as SyncError { throw e }
          catch { throw SyncError.offline }
    }
}
