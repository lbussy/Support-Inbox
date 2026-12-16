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
    private let executable: URL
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

    private func validateExecutable() throws {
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
              posix_spawn_file_actions_adddup2(&actions, snapshot.fileDescriptor, 3) == 0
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
        try validateExecutable()
        var secret: Data
        do { secret = try identities.lookup(project: project, key: receipt.key) }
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
            let n = read(fd, &buffer, min(65536, receipt.archiveSize - total + 1))
            if n > 0 {
                total += n
                guard total <= receipt.archiveSize else { throw VerificationError.limit }
                if collect { plaintext.append(contentsOf: buffer.prefix(n)) }
                buffer.withUnsafeBytes { hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0.prefix(n))) }
            } else {
                if n == 0 {
                    let result = waitpid(pid, &status, WNOHANG)
                    if result == pid {
                        reaped = true
                        guard status == 0 else { throw VerificationError.authentication }
                        break
                    }
                    if result < 0 && errno != EINTR {
                        reaped = errno == ECHILD
                        throw VerificationError.authentication
                    }
                } else if errno != EAGAIN && errno != EINTR {
                    throw VerificationError.authentication
                }
                try await Task.sleep(for: .milliseconds(1))
            }
        }
        guard total == receipt.archiveSize, hash.finalize().hex == receipt.archiveHash
        else { throw VerificationError.archiveMismatch }
        return plaintext
    }
}
