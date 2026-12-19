import SwiftUI

/// Open rooms from the coordinator. Listing works; joining needs the netplay port.
struct SessionsView: View {
    private let client = CoordinatorClient()

    @State private var sessions: [OpenSession] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var code = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Room code, like FLF-733", text: $code)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        Button("Join") {}.disabled(true)
                    }
                } footer: {
                    Text("Joining a room isn't available on iOS yet.")
                }

                Section("Open rooms") {
                    if let errorText {
                        Text(errorText).foregroundStyle(.secondary)
                    } else if sessions.isEmpty && !loading {
                        Text("No open rooms right now.").foregroundStyle(.secondary)
                    }
                    ForEach(sessions) { room in
                        RoomRow(room: room)
                    }
                }
            }
            .navigationTitle("Sessions")
            .overlay { if loading && sessions.isEmpty { ProgressView() } }
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            sessions = try await client.listSessions()
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct RoomRow: View {
    let room: OpenSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(room.romTitle ?? "Unknown game").font(.headline)
                Spacer()
                Text(room.code).font(.subheadline.monospaced()).foregroundStyle(.secondary)
            }
            Text(detail).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var detail: String {
        var parts: [String] = []
        if let console = room.console { parts.append(console.label) }
        if let host = room.hostName { parts.append("Hosted by \(host)") }
        parts.append("\(room.players) playing")
        if !room.ready { parts.append("setting up") }
        return parts.joined(separator: " · ")
    }
}
