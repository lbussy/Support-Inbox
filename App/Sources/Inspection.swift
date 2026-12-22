import AppKit
import SwiftUI
import IntakeSecurity
import DropboxIntegration
import UniformTypeIdentifiers

@MainActor @Observable
final class InspectionModel {
    let reviewer: ManualInspection
    private var work: Task<Void, Never>?
    var report: InspectionReport?
    var localContext: String?
    var links = [SubmissionLink]()
    var selected: String?
    var message: String?
    var blocked = false
    var busy: Bool { work != nil }

    var onInspection: (() -> Void)?
    var onInvitation: ((UUID, DirectCandidate) -> Void)?
    init(root: URL) { reviewer = ManualInspection(root: root, artworkWorker: Bundle.main.executableURL) }

    private var directReview: UUID?
    private var archivedReview = false
    func invalidateDirect(live: Set<UUID>, saved: Set<UUID>) {
        if let directReview, !(archivedReview ? saved : live).contains(directReview) { clear() }
    }

    func clear() {
        directReview = nil
        work?.cancel()
        localContext = nil
        links = []
        report = nil
        message = nil
        blocked = false
        selected = nil
    }

    func choose() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.title = "Import Submission"
        panel.message = "Choose a QRSSMac ZIP or an encrypted .age file and its receipt together. A private local copy of the archive will be retained."
        panel.prompt = "Import"
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = false
        panel.allowedContentTypes = [.zip, .json, UTType(filenameExtension: "age") ?? .data]
        guard panel.runModal() == .OK else { return }
        load(panel.urls)
    }

    func load(_ urls: [URL], direct: (BetaReader, DirectCandidate)? = nil, retained: Bool = false) {
        guard !busy else { return }
        clear()
        directReview = direct?.1.id
        archivedReview = retained
        work = Task {
            defer {
                work = nil
                if Task.isCancelled { clear() }
            }
            do {
                var context: String?
                var invitation: Concern?
                let result: InspectionReport
                if let (reader, item) = direct {
                    let copy = retained ? try await reader.archived(item) : try await reader.snapshot(item)
                    try Task.checkCancellation()
                    if let id = copy.invitationID, !retained { onInvitation?(id, item) }
                    do {
                        result = try await inspect(pi: true, direct: copy)
                    } catch let failure as ImportFailure {
                        switch failure {
                        case .quarantined, .alreadyBlocked:
                            try await reader.inspected(item, copy: copy, result: nil)
                            onInspection?()
                        default: break
                        }
                        throw failure
                    }
                    try await reader.inspected(item, copy: copy, result: result)
                    onInspection?()
                    if let book = try? BookStore(root: .applicationSupportDirectory, namespace: reader.namespace).load() {
                        let matches = book.match(issue: copy.issue, invitation: copy.invitationID)
                        if matches.count == 1, let item = matches.first {
                            if copy.invitationID != nil { invitation = item }
                            context = [item.issue.isEmpty ? "" : "#" + item.issue, item.name, item.callsign ?? "", item.email ?? "", item.contact, item.notes]
                                .filter { !$0.isEmpty }.joined(separator: " · ")
                        } else if matches.count > 1 { context = "Multiple local records. Review the issue links in PINs." }
                    }
                } else if urls.count == 1, urls[0].pathExtension.lowercased() == "zip" {
                    result = try await reviewer.legacyZIP(urls[0])
                } else if urls.count == 2,
                          let cipher = urls.first(where: { $0.pathExtension == "age" }),
                          let receipt = urls.first(where: { $0.lastPathComponent.hasSuffix(".receipt.json") }) {
                    result = try await encrypted(cipher, receipt)
                } else {
                    message = "Select one QRSSMac ZIP or select the .age and .receipt.json files together."
                    return
                }
                try Task.checkCancellation()
                links = SubmissionLink.destinations(issue: result.issueNumber, invitation: invitation)
                localContext = context
                report = result
            } catch is CancellationError {
                return
            } catch ImportFailure.quarantined(let reason) {
                blocked = true
                message = reason.rawValue + ". The local copy is isolated. Request a fresh export."
            } catch ImportFailure.alreadyBlocked {
                blocked = true
                message = "This submission is already blocked. Keep the original for review."
            } catch VerificationError.denied {
                return
            } catch VerificationError.unapprovedKey {
                message = "This recipient is not approved for the selected project. Check local inspection settings."
            } catch VerificationError.missingIdentity {
                message = "The development identity is unavailable. Check Keychain access."
            } catch VerificationError.executable {
                message = "Check the installed age executable and its approved SHA-256."
            } catch VerificationError.limit {
                message = "The file exceeds the project limit. Check the selected export."
            } catch is SyncError where direct?.1.invitationStem != nil {
                message = "Cannot match this anonymous pair. Check the invitation record and check the project folder."
            } catch is VerificationError {
                message = "Verification stopped. Check the matching receipt, file, and project before retrying."
            } catch {
                message = "Could not inspect this file. Check local storage space, permissions, and the source file."
            }
        }
    }

    private func encrypted(_ file: URL, _ receipt: URL) async throws -> InspectionReport {
        let prompt = NSAlert()
        prompt.messageText = "Which project produced this submission?"
        prompt.informativeText = "Select the expected project independently of the filename."
        prompt.addButton(withTitle: "WsprryPi")
        prompt.addButton(withTitle: "QRSSMac")
        prompt.addButton(withTitle: "Cancel")
        let choice = prompt.runModal()
        guard choice == .alertFirstButtonReturn || choice == .alertSecondButtonReturn else {
            throw VerificationError.denied
        }
        return try await inspect(pi: choice == .alertFirstButtonReturn, files: (file, receipt))
    }

    private func inspect(pi: Bool, files: (URL, URL)? = nil, direct: DirectSnapshot? = nil) async throws -> InspectionReport {
        let project = pi ? "WsprryPi" : "QRSSMac"
        let settings = UserDefaults.standard
        guard let path = settings.string(forKey: "InspectionAgePath"), path.hasPrefix("/"),
              let pin = settings.string(forKey: "InspectionAgeSHA256") else { throw VerificationError.executable }
        let age = try Age(executable: URL(fileURLWithPath: path), sha256: pin)
        let keys = Set(settings.stringArray(forKey: project + "InspectionKeys") ?? [])
        let approve: @Sendable (String, String) async -> Bool = { id, _ in
            await MainActor.run {
                guard !Task.isCancelled else { return false }
                let alert = NSAlert()
                alert.messageText = "Decrypt \(project) case \(id)?"
                alert.informativeText = InspectionReport.warning + "\n\nSupport Inbox will decrypt and inspect this archive locally without running its contents."
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Decrypt and Inspect")
                return alert.runModal() == .alertSecondButtonReturn
            }
        }
        if let direct {
            return try await reviewer.direct(direct.cipher, receipt: direct.receipt, issue: direct.issue,
                approvedKeys: keys, age: age, identities: BetaPiIdentity(), approve: approve)
        }
        guard let (file, receipt) = files else { throw VerificationError.binding }
        return try await reviewer.encrypted(file, receipt: receipt, wsprrypi: pi, approvedKeys: keys,
            age: age, identities: KeychainIdentities(environment: .development), approve: approve)
    }
}

struct InspectionView: View {
    @Bindable var model: InspectionModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Archive inspection").font(.headline)
                Spacer()
                if model.busy {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { model.clear() }
                } else {
                    Button("Import…", systemImage: "square.and.arrow.down") { model.choose() }
                }
            }.padding()
            Divider()
            if let report = model.report {
                details(report)
            } else if let message = model.message {
                ContentUnavailableView {
                    Label(model.blocked ? "Quarantined" : "Inspection stopped",
                          systemImage: model.blocked ? "shield.slash" : "exclamationmark.triangle")
                        .foregroundStyle(model.blocked ? Color.red : .orange)
                } description: { Text(message).foregroundStyle(Color(nsColor: .labelColor)) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.busy {
                Spacer()
                Text("Checking submission…")
                Spacer()
            } else {
                ContentUnavailableView("Choose a diagnostic submission", systemImage: "doc.zipper",
                    description: Text("Import a QRSSMac ZIP or an encrypted archive with its receipt.\nA private local copy is retained.").foregroundColor(Color(nsColor: .labelColor)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 760, minHeight: 480)
    }

    @ViewBuilder private func details(_ report: InspectionReport) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(report.project).font(.title2.bold())
                if report.duplicate { Text("Previously received").foregroundStyle(.secondary) }
                Spacer()
                Text(report.origin == .dropbox ? "Project folder · Direct upload" : report.origin.rawValue).foregroundStyle(.secondary)
            }
            Label(InspectionReport.warning, systemImage: "exclamationmark.triangle.fill")
                .labelStyle(InspectionLabel(color: .orange))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(InspectionReport.warning)
                .accessibilityIdentifier("archive-content-warning")
            Label(report.checks.rawValue, systemImage: "checkmark.circle.fill")
                .labelStyle(InspectionLabel(color: .green))
                .fixedSize(horizontal: false, vertical: true)
            if !model.links.isEmpty {
                HStack(spacing: 16) {
                    ForEach(model.links) { link in
                        Link(destination: link.id) {
                            Text(verbatim: link.title).lineLimit(1).truncationMode(.middle)
                        }.help(link.title)
                    }
                }
            }
            if let note = model.localContext, !note.isEmpty {
                DisclosureGroup("Local notes · Maintainer supplied") {
                    ScrollView { Text(verbatim: note).textSelection(.enabled) }.frame(maxHeight: 90)
                }
            }
            HStack {
                Text(report.quality.rawValue)
                if report.warnings > 0 {
                    Label(report.warnings == 1 ? "1 collection warning" : "\(report.warnings) collection warnings", systemImage: "exclamationmark.circle")
                        .labelStyle(InspectionLabel(color: .orange))
                }
            }
        }.padding(18)
        Divider()
        HSplitView {
            Table(report.entries, selection: $model.selected) {
                TableColumn("File") { entry in
                    Text(verbatim: entry.path).lineLimit(1).truncationMode(.middle).help(entry.path)
                }
                TableColumn("Size") { entry in
                    Text(Int64(entry.bytes), format: .byteCount(style: .file)).monospacedDigit()
                }.width(78)
            }
            .frame(minWidth: 270, idealWidth: 345)
            .accessibilityLabel("Diagnostic inventory")
            Group {
                if let entry = report.entries.first(where: { $0.path == model.selected }) {
                    if let text = entry.preview {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: entry.path).font(.headline).lineLimit(1).truncationMode(.middle)
                            if entry.bytes > text.utf8.count { Text("Partial text preview").foregroundStyle(.secondary) }
                            ScrollView {
                                Text(verbatim: text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.padding()
                    } else {
                        ContentUnavailableView("No text preview", systemImage: "doc")
                    }
                } else {
                    ContentUnavailableView("Select a file", systemImage: "doc.text",
                                           description: Text("Only plain text is previewed.").foregroundColor(Color(nsColor: .labelColor)))
                }
            }.frame(minWidth: 310, maxWidth: .infinity, maxHeight: .infinity)
        }
        Divider()
        HStack {
            Text("\(report.entries.count) files")
            Spacer()
            Text("SHA-256").foregroundStyle(.secondary)
            Text(verbatim: report.fingerprint).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
        }.padding(12)
    }
}

private struct InspectionLabel: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack { configuration.icon.foregroundStyle(color); configuration.title }
    }
}
