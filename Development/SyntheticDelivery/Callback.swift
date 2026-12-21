import Foundation

// Compile with the application's LoopbackCallback and String.wire.
// The qualification helper has no Keychain or persistent OAuth session.
enum SyncError: Error { case offline, busy, authorization }

@main struct Callback {
    static func main() {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard let offset = input.firstIndex(of: 10), offset > 0,
              let state = String(data: input.prefix(offset), encoding: .ascii) else { exit(1) }
        let bytes = Data(input.dropFirst(offset + 1))
        switch LoopbackCallback.parse(bytes, state: state) {
        case .accepted(let url):
            guard let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "code" })?.value else { exit(1) }
            print("accepted " + code)
        case .denied: print("denied")
        case .invalid: print("invalid")
        }
    }
}
