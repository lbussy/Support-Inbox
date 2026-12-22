import CryptoKit
import Darwin
import Foundation
import IntakePersistence
import LocalAuthentication
import Security

public protocol Identities: Sendable {
    /// Return one native age identity line without a terminator or comments.
    func lookup(project: Project, key: String) throws -> Data
}

/// Explicit manual decryption only. No provider path or receipt text selects a file.
public struct BetaPiIdentity: Identities {
    public init() {}

    public func lookup(project: Project, key: String) throws -> Data {
        guard project == .wsprrypi, key == "wsprrypi-bundle-2026-01" else {
            throw VerificationError.unapprovedKey
        }
        let url = URL.applicationSupportDirectory.appendingPathComponent(
            "WsprryPi Support Intake/keys/encryption/wsprrypi-bundle-2026-01.age-identity.txt")
        return try Self.readIdentity(at: url)
    }

    static func readIdentity(at url: URL) throws -> Data {
        // Enforce the whole path in the same operation that opens the descriptor.
        let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW_ANY | O_NONBLOCK)
        guard fd >= 0 else { throw VerificationError.missingIdentity }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var meta = stat()
        guard fstat(fd, &meta) == 0, meta.st_uid == geteuid(), meta.st_nlink == 1,
              meta.st_mode & S_IFMT == S_IFREG, meta.st_mode & 0o7777 == 0o400,
              meta.st_size > 0, meta.st_size <= 4096,
              var data = try file.read(upToCount: 4097), data.count == meta.st_size
        else { throw VerificationError.missingIdentity }
        defer { data.resetBytes(in: data.startIndex..<data.endIndex) }
        let lines = data.split(separator: 10).filter { $0.first != 35 }
        guard lines.count == 1 else { throw VerificationError.missingIdentity }
        return Data(lines[0])
    }
}

public struct KeychainIdentities: Identities {
    public enum Environment: String, Sendable { case development, production }
    private let service: String

    public init(environment: Environment) {
        service = "Support Inbox.age." + environment.rawValue
    }

    public func lookup(project: Project, key: String) throws -> Data {
        let context = LAContext()
        context.interactionNotAllowed = true
        let query: [String: Any] = [
            kSecUseAuthenticationContext as String: context,
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: project.rawValue + ":" + key,
            kSecAttrSynchronizable as String: false,
            kSecUseDataProtectionKeychain as String: true,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var value: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
              let data = value as? Data else { throw VerificationError.missingIdentity }
        return data
    }
}

// Only ciphertext is ever written here. Rehash the exact stream copied from the vault.
final class SnapshotFile {
    let handle: FileHandle
    private var header = Data()

    init(_ handle: FileHandle) { self.handle = handle }

    func append(_ bytes: Data) throws {
        header.append(bytes.prefix(8192 - header.count))
        do { try handle.write(contentsOf: bytes) } catch { throw VerificationError.unavailable }
    }

    func finish() throws {
        do { try handle.seek(toOffset: 0) } catch { throw VerificationError.unavailable }
        // Require one native recipient. Leave parsing, MAC, and payload authentication to age.
        guard let end = header.range(of: Data("\n--- ".utf8)),
              let text = String(data: header[..<end.lowerBound], encoding: .ascii),
              text.hasPrefix("age-encryption.org/v1\n"),
              text.components(separatedBy: "\n-> ").count == 2,
              text.hasPrefix("age-encryption.org/v1\n-> X25519 ") ||
              text.hasPrefix("age-encryption.org/v1\n-> mlkem768x25519 ")
        else { throw VerificationError.authentication }
    }
}

public struct Age: Sendable {
    fileprivate let executable: URL
    private let pin: String
    private let timeout: Duration

    /// The deployment supplies an independently approved digest and a protected executable location.
    public init(executable: URL, sha256: String, timeout: Duration = .seconds(30)) throws {
        guard executable.isFileURL, !executable.path.utf8.contains(0), sha256.matches("[0-9a-f]{64}"),
              timeout > .zero, timeout <= .seconds(60) else { throw VerificationError.executable }
        self.executable = executable.resolvingSymlinksInPath()
        self.pin = sha256
        self.timeout = timeout
    }

    public func validateExecutable() throws {
        let fd = open(executable.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw VerificationError.executable }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & 0o022 == 0,
              try Fingerprint.read(file, limit: 64 * 1024 * 1024).sha256 == pin
        else { throw VerificationError.executable }
    }

    // No inherited environment, extra descriptors, or reporter-controlled paths.
    private func launch(_ snapshot: FileHandle, input: Pipe, output: Pipe) throws -> pid_t {
        // When the snapshot already occupies fd 3, dup2(3, 3) can leave close-on-exec
        // set on Darwin. Always use a distinct source above the child descriptor range.
        let source = fcntl(snapshot.fileDescriptor, F_DUPFD_CLOEXEC, 4)
        guard source >= 0 else { throw VerificationError.executable }
        defer { close(source) }
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { throw VerificationError.executable }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else { throw VerificationError.executable }
        defer { posix_spawnattr_destroy(&attributes) }
        guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
              posix_spawn_file_actions_adddup2(&actions, input.fileHandleForReading.fileDescriptor, 0) == 0,
              posix_spawn_file_actions_adddup2(&actions, output.fileHandleForWriting.fileDescriptor, 1) == 0,
              posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0) == 0,
              posix_spawn_file_actions_adddup2(&actions, source, 3) == 0
        else { throw VerificationError.executable }
        var args = ["age", "-d", "-i", "-", "/dev/fd/3"].map { (argument: String) in argument.withCString { strdup($0) } }
        defer { for arg in args { free(arg) } }
        guard !args.contains(where: { $0 == nil }) else { throw VerificationError.executable }
        args.append(nil)
        var empty: UnsafeMutablePointer<CChar>?
        var pid: pid_t = 0
        guard posix_spawn(&pid, executable.path, &actions, &attributes, &args, &empty) == 0
        else { throw VerificationError.executable }
        return pid
    }

    func authenticate(_ snapshot: FileHandle, receipt: Receipt, project: Project, identities: any Identities,
                      collect: Bool, beforeLaunch: @Sendable () async throws -> Void) async throws -> Data {
        try await authenticate(snapshot, size: receipt.archiveSize, hash: receipt.archiveHash, collect: collect,
                               lookup: { try identities.lookup(project: project, key: receipt.key) }, beforeLaunch: beforeLaunch)
    }

    func authenticate(_ snapshot: FileHandle, size: Int, hash expected: String, collect: Bool,
                      lookup: @Sendable () throws -> Data,
                      beforeLaunch: @Sendable () async throws -> Void) async throws -> Data {
        try validateExecutable()
        var secret: Data
        do { secret = try lookup() }
        catch { throw VerificationError.missingIdentity }
        defer { secret.resetBytes(in: secret.startIndex..<secret.endIndex) }
        guard (secret.count == 74 && secret.starts(with: "AGE-SECRET-KEY-1".utf8) ||
               secret.count == 77 && secret.starts(with: "AGE-SECRET-KEY-PQ-1".utf8)),
              secret.allSatisfy({ $0 == 45 || (48...57).contains($0) || (65...90).contains($0) })
        else { throw VerificationError.missingIdentity }

        // A credential lookup can suspend effective authorization or outlive a tool update.
        try await beforeLaunch()
        try validateExecutable()
        let input = Pipe(), output = Pipe()
        let fd = output.fileHandleForReading.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw VerificationError.unavailable }
        let deadline = ContinuousClock.now + timeout
        try Task.checkCancellation()
        do {
            secret.append(10)
            try input.fileHandleForWriting.write(contentsOf: secret)
            try input.fileHandleForWriting.close()
        } catch { throw VerificationError.executable }
        let pid = try launch(snapshot, input: input, output: output)
        secret.resetBytes(in: secret.startIndex..<secret.endIndex)
        var status: Int32 = 0
        var reaped = false
        defer {
            if !reaped {
                kill(pid, SIGKILL)
                while waitpid(pid, &status, 0) < 0 && errno == EINTR {}
            }
        }
        try output.fileHandleForWriting.close()
        var plaintext = Data()
        var hash = SHA256(), total = 0
        var buffer = [UInt8](repeating: 0, count: 65536)
        defer { buffer.withUnsafeMutableBytes { _ = $0.initializeMemory(as: UInt8.self, repeating: 0) } }
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw VerificationError.timeout }
            let n = read(fd, &buffer, min(65536, size - total + 1))
            if n > 0 {
                total += n
                guard total <= size else { throw VerificationError.limit }
                if collect { plaintext.append(contentsOf: buffer.prefix(n)) }
                buffer.withUnsafeBytes { hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0.prefix(n))) }
            } else {
                if n == 0 {
                    let result = waitpid(pid, &status, WNOHANG)
                    if result == pid {
                        reaped = true
                        // A signal or tool runtime failure is not evidence of corrupt ciphertext.
                        guard status == 0 || status == (1 << 8) else { throw VerificationError.unavailable }
                        guard status == 0 else { throw VerificationError.authentication }
                        break
                    }
                    if result < 0 && errno != EINTR {
                        reaped = errno == ECHILD
                        throw VerificationError.unavailable
                    }
                } else if errno != EAGAIN && errno != EINTR {
                    throw VerificationError.unavailable
                }
                try await Task.sleep(for: .milliseconds(1))
            }
        }
        guard total == size, hash.finalize().hex == expected
        else { throw VerificationError.archiveMismatch }
        return plaintext
    }
}

/// A local key reference. The identity is never encoded into the project registry.
public struct ProjectKey: Codable, Sendable, Equatable {
    public let project: String
    public let label: String
    public let recipient: String
    public let reference: UUID
    private let fingerprint: String

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Support Inbox.standard.development",
            kSecAttrAccount as String: project + ":" + label + ":" + reference.uuidString,
            kSecAttrSynchronizable as String: false, kSecUseDataProtectionKeychain as String: true,
        ]
    }

    public func identity() throws -> Data {
        var request = query
        let context = LAContext()
        context.interactionNotAllowed = true
        request[kSecUseAuthenticationContext as String] = context
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
            let bytes = result as? Data, SHA256.hash(data: bytes).hex == fingerprint
        else { throw VerificationError.missingIdentity }
        return bytes
    }

    public func revoke() throws {
        let code = SecItemDelete(query as CFDictionary)
        guard code == errSecSuccess || code == errSecItemNotFound else { throw VerificationError.unavailable }
    }

    public static func enroll(
        project: String, label: String, recipient: String, file: URL,
        keygen: URL, pin: String, prepare: @Sendable (ProjectKey) async throws -> Void
    ) async throws -> ProjectKey {
        guard project.wholeMatch(of: /[a-z][a-z0-9-]{0,47}/) != nil, Project(rawValue: project) == nil,
            label.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,63}/) != nil,
            recipient.wholeMatch(of: /age1[a-z0-9]{58}/) != nil
        else { throw VerificationError.binding }
        let tool = try Age(executable: keygen, sha256: pin)
        try tool.validateExecutable()
        var secret = try BetaPiIdentity.readIdentity(at: file)
        defer { secret.resetBytes(in: secret.startIndex..<secret.endIndex) }
        guard secret.count == 74, secret.starts(with: "AGE-SECRET-KEY-1".utf8) else {
            throw VerificationError.missingIdentity
        }
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = tool.executable
        process.arguments = ["-y"]
        process.environment = [:]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        try input.fileHandleForWriting.write(contentsOf: secret + Data([10]))
        try input.fileHandleForWriting.close()
        let deadline = ContinuousClock.now + .seconds(5)
        while process.isRunning {
            guard ContinuousClock.now < deadline else { throw VerificationError.timeout }
            try await Task.sleep(for: .milliseconds(20))
        }
        guard process.terminationStatus == 0,
            try output.fileHandleForReading.read(upToCount: 128) == Data((recipient + "\n").utf8)
        else { throw VerificationError.unapprovedKey }
        let binding = ProjectKey(
            project: project, label: label, recipient: recipient, reference: UUID(),
            fingerprint: SHA256.hash(data: secret).hex)
        try await prepare(binding)
        var request = binding.query
        request[kSecValueData as String] = secret
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        try Task.checkCancellation()
        guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else {
            throw VerificationError.unavailable
        }
        do { _ = try binding.identity() } catch {
            try? binding.revoke()
            throw error
        }
        return binding
    }
}
