import SwiftUI
import UniformTypeIdentifiers

/// Library: a cover grid with search and a console filter, favourites first. The game card opens
/// on tap, like holding a cover in the Android app.
struct LibraryView: View {
    @EnvironmentObject private var library: RomLibrary
    let onPlay: (Rom) -> Void

    @State private var search = ""
    @State private var filter: Console?
    @State private var importing = false
    @State private var card: Rom?
    @State private var notice: String?

    private var visible: [Rom] {
        library.roms.filter { rom in
            (filter == nil || rom.console == filter)
                && (search.isEmpty || rom.displayName.localizedCaseInsensitiveContains(search))
        }
    }

    private var consolesPresent: [Console] {
        Console.allCases.filter { c in library.roms.contains { $0.console == c } }
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.roms.isEmpty {
                    EmptyLibrary(importing: $importing)
                } else {
                    ScrollView {
                        if consolesPresent.count > 1 {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    FilterChip(title: "All", selected: filter == nil) { filter = nil }
                                    ForEach(consolesPresent) { c in
                                        FilterChip(title: c.label, selected: filter == c) { filter = c }
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 16)], spacing: 16) {
                            ForEach(visible) { rom in
                                Button { card = rom } label: {
                                    Cover(rom: rom, favorite: library.isFavorite(rom))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                    .refreshable { library.refresh() }
                }
            }
            .navigationTitle("Library")
            .searchable(text: $search, prompt: "Search games")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { importing = true } label: { Label("Add games", systemImage: "plus") }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                let added = library.importFiles(urls)
                notice = added == 0 ? "No new games were added." : "Added \(added) game\(added == 1 ? "" : "s")."
            }
            .sheet(item: $card) { rom in
                GameCard(rom: rom, onPlay: {
                    card = nil
                    onPlay(rom)
                })
                .presentationDetents([.medium])
            }
            .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}

private struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(selected ? Color.accentColor : Color(.secondarySystemBackground), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

/// No artwork yet: a tinted tile with the title and console, in place of the Android cover loader.
private struct Cover: View {
    let rom: Rom
    let favorite: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 6) {
                Spacer(minLength: 0)
                Text(rom.displayName)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Text(rom.console.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 170)
            .background(
                LinearGradient(colors: [rom.console.tint, rom.console.tint.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            if favorite {
                Image(systemName: "heart.fill").foregroundStyle(.white).padding(10)
            }
        }
        .opacity(rom.console.playableOnIOS ? 1 : 0.6)
    }
}

private struct GameCard: View {
    @EnvironmentObject private var library: RomLibrary
    @Environment(\.dismiss) private var dismiss
    let rom: Rom
    let onPlay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(rom.displayName).font(.title2.bold())
                Text("\(rom.console.label) · \(ByteCountFormatter.string(fromByteCount: rom.size, countStyle: .file))")
                    .foregroundStyle(.secondary)
            }

            Button(action: onPlay) {
                Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!rom.console.playableOnIOS)

            HStack {
                Button {} label: { Label("Host", systemImage: "antenna.radiowaves.left.and.right").frame(maxWidth: .infinity) }
                Button {} label: { Label("Join with a code", systemImage: "ticket").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.bordered)
            .disabled(true)

            if !rom.console.playableOnIOS {
                Text("\(rom.console.label) games can't be played on iOS yet. This version runs Super Nintendo games.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Online rooms need the netplay layer, which hasn't been ported to iOS yet.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            HStack {
                Button(library.isFavorite(rom) ? "Remove favorite" : "Favorite") {
                    library.toggleFavorite(rom)
                }
                Spacer()
                Button("Delete", role: .destructive) {
                    library.delete(rom)
                    dismiss()
                }
            }
            Spacer(minLength: 0)
        }
        .padding()
    }
}

private struct EmptyLibrary: View {
    @Binding var importing: Bool

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "gamecontroller").font(.system(size: 48)).foregroundStyle(.secondary)
            Text("No games yet").font(.title3.bold())
            Text("Add your own game files here, or copy them into the Emufii folder in the Files app.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Add games") { importing = true }.buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}
