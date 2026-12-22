import Foundation
import Observation
import UserNotifications

enum AlertAccess { case unknown, undecided, blocked, allowed }

@MainActor protocol AlertClient {
    func access() async -> AlertAccess
    func authorize() async throws
    func submit(_ request: UNNotificationRequest) async throws
}

final class MacAlerts: NSObject, UNUserNotificationCenterDelegate, AlertClient {
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func access() async -> AlertAccess {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined { return .undecided }
        return settings.authorizationStatus == .authorized && settings.alertSetting == .enabled &&
            settings.alertStyle != .none ? .allowed : .blocked
    }

    func authorize() async throws {
        _ = try await center.requestAuthorization(options: [.alert])
    }

    func submit(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    nonisolated static var foreground: UNNotificationPresentationOptions { [.banner] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        Self.foreground
    }
}

actor AlertHistory {
    private let root: URL
    private var pending = [String: Set<UUID>]()

    init(root: URL) { self.root = root }

    func record(_ ids: Set<UUID>, namespace: String) -> Int {
        let file = root.appendingPathComponent("PacketAlerts-" + namespace + ".json")
        let previous: Set<UUID>?
        do {
            let data = try Data(contentsOf: file)
            previous = try? JSONDecoder().decode(Set<UUID>.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            previous = nil
        } catch {
            pending[namespace, default: []].formUnion(ids)
            return 0
        }

        let known = (previous ?? []).union(pending[namespace] ?? [])
        let merged = known.union(ids)
        if previous != merged {
            do {
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])
                try JSONEncoder().encode(merged).write(to: file, options: .atomic)
            } catch {
                pending[namespace] = merged
                return 0
            }
        }
        pending[namespace] = nil
        return previous == nil ? 0 : ids.subtracting(known).count
    }
}

@MainActor @Observable
final class PacketAlerts {
    private let client: any AlertClient
    private let defaults: UserDefaults
    private let history: AlertHistory
    private let key = "NotifyNewPackets"
    private var generation = UUID()
    private var session = UUID()
    private(set) var enabled: Bool
    private(set) var access = AlertAccess.unknown
    private(set) var requesting = false
    @ObservationIgnored private var tail: Task<Void, Never>?

    init(client: any AlertClient, defaults: UserDefaults, root: URL) {
        self.client = client
        self.defaults = defaults
        history = AlertHistory(root: root)
        enabled = defaults.bool(forKey: key)
    }

    func invalidate() { session = UUID() }

    func change(_ value: Bool) {
        guard enabled != value else { return }
        generation = UUID()
        defaults.set(value, forKey: key)
        enabled = value
        access = .unknown
        requesting = value
        if value { readAccess(prompt: true) }
    }

    func refresh() {
        if enabled && !requesting { readAccess(prompt: false) }
    }

    private var readID = UUID()
    private func readAccess(prompt: Bool) {
        readID = UUID()
        Task { [generation, readID] in
            guard generation == self.generation else { return }
            var result = await client.access()
            guard generation == self.generation, readID == self.readID else { return }
            if prompt && result == .undecided {
                try? await client.authorize()
                guard generation == self.generation else { return }
                result = await client.access()
            }
            guard generation == self.generation, readID == self.readID else { return }
            access = result
            requesting = false
        }
    }

    #if DEBUG
    private var deliveries = 0
    func settle() async {
        await tail?.value
        while deliveries > 0 || requesting { await Task.yield() }
    }
    #endif

    func observe(_ ids: Set<UUID>, namespace: String, valid: @escaping @MainActor () -> Bool) {
        let eligible = enabled && !requesting && access == .allowed
        // Order disk updates independently of slow system callbacks.
        let record = Task { [tail, history] in
            await tail?.value
            return await history.record(ids, namespace: namespace)
        }
        tail = Task { _ = await record.value }
        guard eligible else { return }
        deliver(record, valid: valid)
    }

    // Standard projects already deduplicate during durable admission, including the first batch.
    func newlyStored(_ count: Int, valid: @escaping @MainActor () -> Bool) {
        guard count > 0, enabled, !requesting, access == .allowed else { return }
        deliver(Task { count }, valid: valid)
    }

    private func deliver(_ record: Task<Int, Never>, valid: @escaping @MainActor () -> Bool) {
        #if DEBUG
        deliveries += 1
        #endif
        Task { [generation, session] in
            #if DEBUG
            defer { deliveries -= 1 }
            #endif
            let count = await record.value
            guard count > 0, generation == self.generation, session == self.session,
                  await client.access() == .allowed, generation == self.generation,
                  session == self.session, access == .allowed, valid() else { return }
            let content = UNMutableNotificationContent()
            content.title = "Support Inbox"
            content.body = count == 1 ? "A new packet is ready for review." : "New packets are ready for review."
            try? await client.submit(UNNotificationRequest(identifier: UUID().uuidString,
                                                           content: content, trigger: nil))
        }
    }
}
