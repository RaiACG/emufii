import SwiftUI

struct RootView: View {
    @EnvironmentObject private var session: EmulatorSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var playing: Rom?

    var body: some View {
        TabView {
            LibraryView(onPlay: { playing = $0 })
                .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            SessionsView()
                .tabItem { Label("Sessions", systemImage: "person.2.wave.2.fill") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .fullScreenCover(item: $playing) { rom in
            PlayerView(rom: rom)
        }
        .onChange(of: scenePhase) { phase in
            // Battery saves reach disk before iOS can suspend the app.
            if phase != .active { session.persist() }
        }
    }
}
