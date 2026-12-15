import SwiftUI
import IntakeCore

private extension Folder {
    var symbol: String {
        switch self {
        case .all: "tray.2"
        case .pi: "antenna.radiowaves.left.and.right"
        case .qr: "waveform"
        case .review: "eye"
        case .pending: "clock"
        case .quarantine: "exclamationmark.shield"
        case .resolved: "checkmark.circle"
        }
    }
}

struct InboxView: View {
    @Bindable var inbox: Inbox
    let importFile: () -> Void
    let settings: () -> Void
    @State private var order = [KeyPathComparator(\Submission.received, order: .reverse)]
    @FocusState private var searching: Bool

    var body: some View {
        HSplitView {
            List(selection: Binding<Folder?>(get: { inbox.folder }, set: { value in
                if let value { inbox.folder = value }
            })) {
                Section("Projects") { filters([.all, .pi, .qr]) }
                Section("Status") { filters([.review, .pending, .quarantine, .resolved]) }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 175, idealWidth: 205, maxWidth: 240)
            .safeAreaInset(edge: .bottom) {
                Label("Sample data", systemImage: "testtube.2").padding()
            }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text(inbox.folder.rawValue).font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: importFile) {
                        Label("Import Submission…", systemImage: "square.and.arrow.down")
                    }.labelStyle(.iconOnly).help("Import Submission… (⌘O)")
                    Button(action: inbox.check) {
                        Label("Check Samples Now", systemImage: "arrow.clockwise")
                    }.labelStyle(.iconOnly).disabled(inbox.busy).help("Check Samples Now (⌘R)")
                    TextField("Search samples", text: $inbox.query).textFieldStyle(.roundedBorder)
                        .frame(width: 170).focused($searching).accessibilityLabel("Search samples")
                    if !inbox.query.isEmpty {
                        Button { inbox.query = ""; searching = true } label: {
                            Label("Clear Search", systemImage: "xmark.circle")
                        }.labelStyle(.iconOnly).help("Clear Search")
                    }
                    Button(action: settings) { Label("Settings", systemImage: "gearshape") }
                        .labelStyle(.iconOnly).help("Settings (⌘,)")
                }.padding(12)
                Divider()
                if inbox.visible.isEmpty {
                    ContentUnavailableView {
                        Label("No matching samples", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try a different case, project, or status.").foregroundStyle(Color(nsColor: .labelColor))
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    content
                }
                Divider()
                HStack {
                    if inbox.busy { ProgressView().controlSize(.small) }
                    Text(inbox.status)
                    if let date = inbox.lastCheck {
                        Text(date, style: .time).monospacedDigit().accessibilityLabel("Last sample check \(date.formatted())")
                    }
                    Spacer()
                    Text("Samples: \(inbox.visible.count)  ·  Simulation only")
                }.font(.subheadline).padding(.horizontal, 14).frame(height: 33)
            }
            .frame(minWidth: 610, maxHeight: .infinity)
        }.frame(minWidth: 820, minHeight: 570)
    }

    private func filters(_ folders: [Folder]) -> some View {
        ForEach(folders) { folder in
            Label(folder.rawValue, systemImage: folder.symbol)
                .badge(inbox.contents(folder).count)
                .tag(folder)
        }
    }

    private var content: some View {
        VSplitView {
            Table(inbox.visible.sorted(using: order), selection: $inbox.selection, sortOrder: $order) {
                TableColumn("Project", value: \.project)
                TableColumn("Case", value: \.id)
                TableColumn("Received", value: \.received) { item in
                    Text(item.received.formatted(date: .numeric, time: .shortened)).monospacedDigit()
                }.width(min: 150)
                TableColumn("Status", value: \.status) { item in
                    Label(item.status, systemImage: item.outcome.folder.symbol)
                }.width(min: 165)
            }.frame(minHeight: 140, idealHeight: 250)
            detail.frame(minHeight: 285, idealHeight: 320)
        }
    }

    @ViewBuilder private var detail: some View {
        if let item = inbox.selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(item.project)  /  \(item.id)").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Label(item.status, systemImage: item.outcome.folder.symbol)
                        .font(.headline)
                        .foregroundStyle(statusColor(item.outcome))
                    Text(item.outcome.explanation).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 8) {
                        ForEach(Array(zip(["Receipt", "Ciphertext SHA-256", "Dropbox content hash",
                                           "Decryption", "Archive inspection"], item.outcome.results)), id: \.0) { name, result in
                            GridRow {
                                Text(name)
                                Label {
                                    Text(result)
                                } icon: {
                                    resultIcon(result)
                                }
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }.id(item.id)
        } else {
            ContentUnavailableView("Select a sample", systemImage: "tray")
        }
    }

    private func statusColor(_ outcome: Outcome) -> Color {
        switch outcome {
        case .ready: .blue
        case .partial, .legacy, .waiting: .primary
        case .mismatch: .red
        case .resolved: .primary
        }
    }

    private func resultIcon(_ result: String) -> some View {
        let mark: (symbol: String, color: Color) = switch result {
        case "Valid", "Matched", "Authenticated", "Passed": ("checkmark.circle.fill", .green)
        case "Mismatch": ("xmark.circle.fill", .red)
        case "Blocked": ("exclamationmark.triangle.fill", .orange)
        case "Pending": ("clock.fill", .blue)
        case "Unavailable", "Unverified", "Unencrypted": ("minus.circle", .secondary)
        default: ("questionmark.circle", .secondary)
        }
        return Image(systemName: mark.symbol).foregroundStyle(mark.color)
    }
}
