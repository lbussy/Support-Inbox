import CoreServices
import Foundation

// FSEvents also sees in-place writes and File Provider hydration. Treat every batch
// as a hint to rescan the bound folder, never as permission to open an event path.
public final class FolderMonitor {
    private final class Handler {
        let notify: @Sendable () -> Void
        let path: String
        init(_ path: String, _ notify: @escaping @Sendable () -> Void) {
            self.path = path
            self.notify = notify
        }
    }
    private let stream: FSEventStreamRef

    public init(_ folder: SyncFolder, notify: @escaping @Sendable () -> Void) throws {
        try folder.check()
        let handler = Handler(folder.path, notify)
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(handler).toOpaque(),
            retain: { UnsafeRawPointer(Unmanaged<Handler>.fromOpaque($0!).retain().toOpaque()) },
            release: { Unmanaged<Handler>.fromOpaque($0!).release() }, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagFileEvents
        let created = withExtendedLifetime(handler) {
            FSEventStreamCreate(nil, { _, info, count, paths, flags, _ in
                guard let info else { return }
                let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
                let uncertain = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs |
                    kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagUnmount |
                    kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped)
                let handler = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
                for i in 0..<count {
                    let path = String(cString: names[i])
                    let name = String(path.split(separator: "/").last ?? "")
                    if flags[i] & uncertain != 0 || path == handler.path ||
                        directStem("/Incoming/" + name.lowercased(), root: "/Incoming", project: .wsprrypi) != nil {
                        handler.notify()
                        return
                    }
                }
            }, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
               0.25, FSEventStreamCreateFlags(flags))
        }
        guard let created else { throw SyncError.folderIdentity }
        FSEventStreamSetDispatchQueue(created, .main)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            throw SyncError.folderIdentity
        }
        stream = created
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
