import Foundation

/// The games in `Documents/ROMs`. With file sharing on, that folder shows up in the Files app, so
/// players can drop games in; `importFiles` does the same from inside the app.
@MainActor
final class RomLibrary: ObservableObject {
    @Published private(set) var roms: [Rom] = []
    @Published private(set) var favorites: Set<String>

    private let favoritesKey = "library.favorites"

    var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ROMs", isDirectory: true)
    }

    init() {
        favorites = Set(UserDefaults.standard.stringArray(forKey: favoritesKey) ?? [])
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        refresh()
    }

    func refresh() {
        let keys: [URLResourceKey] = [.fileSizeKey, .creationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        roms = files.compactMap { url in
            guard let console = Console.forExtension(url.pathExtension) else { return nil }
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile ?? true else { return nil }
            return Rom(url: url, console: console,
                       size: Int64(values?.fileSize ?? 0),
                       addedAt: values?.creationDate ?? .distantPast)
        }
        .sorted { lhs, rhs in
            let lf = favorites.contains(lhs.id), rf = favorites.contains(rhs.id)
            if lf != rf { return lf }  // favourites first, as in the Android library
            return lhs.sortName < rhs.sortName
        }
    }

    /// Copies files picked in the document picker into the library folder. Returns how many were added.
    @discardableResult
    func importFiles(_ urls: [URL]) -> Int {
        var added = 0
        for source in urls {
            let scoped = source.startAccessingSecurityScopedResource()
            defer { if scoped { source.stopAccessingSecurityScopedResource() } }
            guard Console.forExtension(source.pathExtension) != nil else { continue }
            let target = folder.appendingPathComponent(source.lastPathComponent)
            if FileManager.default.fileExists(atPath: target.path) { continue }
            if (try? FileManager.default.copyItem(at: source, to: target)) != nil { added += 1 }
        }
        refresh()
        return added
    }

    func delete(_ rom: Rom) {
        try? FileManager.default.removeItem(at: rom.url)
        favorites.remove(rom.id)
        saveFavorites()
        refresh()
    }

    func toggleFavorite(_ rom: Rom) {
        if favorites.contains(rom.id) { favorites.remove(rom.id) } else { favorites.insert(rom.id) }
        saveFavorites()
        refresh()
    }

    func isFavorite(_ rom: Rom) -> Bool { favorites.contains(rom.id) }

    private func saveFavorites() {
        UserDefaults.standard.set(Array(favorites), forKey: favoritesKey)
    }
}
