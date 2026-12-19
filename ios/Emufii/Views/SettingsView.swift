import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var library: RomLibrary
    @AppStorage("display.smooth") private var smooth = false
    @AppStorage("controls.haptics") private var haptics = true

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Display") {
                    Toggle("Smooth scaling", isOn: $smooth)
                }
                Section("Controls") {
                    Toggle("Haptic feedback", isOn: $haptics)
                }
                Section("Games") {
                    LabeledContent("Folder", value: "Files → Emufii → ROMs")
                    LabeledContent("In library", value: "\(library.roms.count)")
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                    Link("Source code", destination: URL(string: "https://github.com/RaiACG/emufii")!)
                    NavigationLink("Licenses") { LicensesView() }
                }
            }
            .navigationTitle("Settings")
        }
    }
}

/// Emufii is AGPL-3.0 and the SNES core is GPL: the notices and the source offer ship with the app.
private struct LicensesView: View {
    var body: some View {
        List {
            Section {
                Text("Emufii is free software under the GNU Affero General Public License, version 3. The complete source of this app is at github.com/RaiACG/emufii.")
            }
            Section("Components") {
                LabeledContent("Supafaust (SNES core)", value: "GPL-2.0-or-later")
            }
            Section {
                Text("The Android build lists every third-party component and its notice under Settings → About → Credits. Notices for the iOS build are kept in ios/README.md until a matching in-app list is added.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Licenses")
    }
}
