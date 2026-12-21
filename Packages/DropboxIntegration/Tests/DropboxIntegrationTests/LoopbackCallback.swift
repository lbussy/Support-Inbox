#if SWIFT_PACKAGE
@testable import DropboxIntegration
#endif
import Darwin
import Foundation

/// One browser return per explicit authorization. No public interface or persistent service.
enum LoopbackCallback {
    static let port: UInt16 = 53682
    static let path = "/dropbox/oauth/callback"
    static let authority = "localhost:\(port)"
    static let redirect = URL(string: "http://\(authority)\(path)")!
    private static let maximum = 16 * 1024

    private static func configure(_ fd: Int32) throws {
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            throw SyncError.offline
        }
        var yes: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout.size(ofValue: yes))) == 0
        else { throw SyncError.offline }
    }

    private static func listener(_ family: Int32) throws -> Int32 {
        let fd = socket(family, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SyncError.offline }
        do {
            try configure(fd)
            var yes: Int32 = 1
            let length = socklen_t(MemoryLayout<Int32>.size)
            guard setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, length) == 0 else { throw SyncError.offline }
            func bindAddress<T>(_ address: inout T) throws {
                let size = socklen_t(MemoryLayout<T>.size)
                let result = withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, size) }
                }
                guard result == 0, listen(fd, 4) == 0 else { throw SyncError.busy }
            }
            if family == AF_INET6 {
                guard setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &yes, length) == 0 else { throw SyncError.offline }
                var address = sockaddr_in6()
                address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
                address.sin6_family = sa_family_t(AF_INET6)
                address.sin6_port = port.bigEndian
                address.sin6_addr = in6addr_loopback
                try bindAddress(&address)
            } else {
                var address = sockaddr_in()
                address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                address.sin_family = sa_family_t(AF_INET)
                address.sin_port = port.bigEndian
                address.sin_addr.s_addr = UInt32(INADDR_LOOPBACK).bigEndian
                try bindAddress(&address)
            }
            return fd
        } catch {
            close(fd)
            throw error
        }
    }

    enum Result: Equatable {
        case accepted(URL), denied, invalid
    }

    static func parse(_ bytes: Data, state: String) -> Result {
        guard bytes.count <= maximum, bytes.suffix(4) == Data("\r\n\r\n".utf8),
              let text = String(data: bytes.dropLast(4), encoding: .ascii) else { return .invalid }
        let lines = text.components(separatedBy: "\r\n")
        guard lines.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (32...126).contains($0) } }) else {
            return .invalid
        }
        let first = lines[0].components(separatedBy: " ")
        guard first.count == 3, first[0] == "GET", first[2] == "HTTP/1.1",
              first[1].hasPrefix(path + "?"), !first[1].contains("#") else { return .invalid }
        var host = false
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return .invalid }
            let name = line[..<colon].lowercased()
            guard !name.isEmpty, !name.contains(" ") else { return .invalid }
            switch name {
            case "host":
                guard !host, line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces) == authority
                else { return .invalid }
                host = true
            case "content-length", "transfer-encoding", "expect", "upgrade": return .invalid
            default: break
            }
        }
        guard host, !state.isEmpty,
              let url = URL(string: "http://\(authority)" + first[1], encodingInvalidCharacters: false),
              url.absoluteString.utf8.count <= 8192,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              items.filter({ $0.name == "state" }) == [URLQueryItem(name: "state", value: state)]
        else { return .invalid }
        if items.contains(where: { $0.name == "error" }) { return .denied }
        guard items.count == 2, let code = items.first(where: { $0.name == "code" })?.value,
              code.wire(4096) else { return .invalid }
        return .accepted(url)
    }

    private static func handle(_ fd: Int32, state: String, until: ContinuousClock.Instant) async throws -> Result {
        defer { close(fd) }
        try configure(fd)
        let limit = min(until, .now + .seconds(2))
        var request = Data()
        var buffer = [UInt8](repeating: 0, count: 2048)
        while .now < limit && request.count < maximum {
            try Task.checkCancellation()
            let n = recv(fd, &buffer, min(buffer.count, maximum - request.count), 0)
            if n < 0 && (errno == EAGAIN || errno == EINTR) {
                try await Task.sleep(for: .milliseconds(10))
                continue
            }
            guard n > 0 else { return .invalid }
            request.append(contentsOf: buffer.prefix(n))
            if request.range(of: Data("\r\n\r\n".utf8)) != nil { break }
        }
        try Task.checkCancellation()
        guard .now < until else { throw SyncError.authorization }
        let result: Result = ContinuousClock.now < limit ? parse(request, state: state) : .invalid
        let status = result == .invalid ? "400 Bad Request" : "200 OK"
        let message = result == .invalid ? "Invalid request." : "Return to Support Inbox. You may close this tab."
        let reply = "HTTP/1.1 \(status)\r\nContent-Type: text/plain\r\nCache-Control: no-store\r\n" +
            "Referrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: \(message.utf8.count)\r\n\r\n\(message)"
        _ = reply.withCString { send(fd, $0, reply.utf8.count, 0) }
        return result
    }

    static func receive(state: String, until: ContinuousClock.Instant,
                        ready: @MainActor @Sendable () throws -> Void) async throws -> URL {
        try Task.checkCancellation()
        let ipv4 = try listener(AF_INET)
        defer { close(ipv4) }
        let ipv6 = try listener(AF_INET6)
        defer { close(ipv6) }
        guard .now < until else { throw SyncError.authorization }
        try await ready()
        var attempts = 0
        while .now < until && attempts < 32 {
            try Task.checkCancellation()
            for socket in [ipv4, ipv6] where attempts < 32 && .now < until {
                let fd = accept(socket, nil, nil)
                if fd < 0 {
                    guard errno == EAGAIN || errno == EINTR else { throw SyncError.offline }
                    continue
                }
                attempts += 1
                let result = try await handle(fd, state: state, until: until)
                try Task.checkCancellation()
                guard .now < until else { throw SyncError.authorization }
                switch result {
                case .accepted(let url): return url
                case .denied: throw SyncError.authorization
                case .invalid: continue
                }
            }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw SyncError.authorization
    }
}
