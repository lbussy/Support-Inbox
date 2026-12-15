import Foundation
import IntakeCore

public struct Samples: SampleSource {
    public init() {}
    public func check() async throws {
        try await Task.sleep(for: .seconds(2))
    }

    public static func cases(now: Date = .now) -> [Submission] {
        let pi = Folder.pi.rawValue, qr = Folder.qr.rawValue
        return [
            Submission("Case 492", project: pi, received: now.addingTimeInterval(-600), outcome: .ready),
            Submission("Case 491", project: qr, received: now.addingTimeInterval(-3900), outcome: .partial),
            Submission("Case 490", project: pi, received: now.addingTimeInterval(-86000), outcome: .mismatch),
            Submission("Anonymous", project: qr, received: now.addingTimeInterval(-172800), outcome: .legacy),
            Submission("Case 489", project: pi, received: now.addingTimeInterval(-190000), outcome: .waiting),
            Submission("Case 488", project: qr, received: now.addingTimeInterval(-260000), outcome: .resolved)
        ]
    }
}
