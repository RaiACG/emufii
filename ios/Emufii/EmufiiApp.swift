import SwiftUI

@main
struct EmufiiApp: App {
    @StateObject private var library = RomLibrary()
    @StateObject private var session = EmulatorSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(session)
        }
    }
}
