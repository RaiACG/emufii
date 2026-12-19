import Foundation

struct Rom: Identifiable, Hashable {
    let url: URL
    let console: Console
    let size: Int64
    let addedAt: Date

    var id: String { url.lastPathComponent }
    var filename: String { url.lastPathComponent }

    /// File name without its extension and without bracketed tags such as `(USA)` or `[!]`.
    var displayName: String {
        var name = url.deletingPathExtension().lastPathComponent
        while let open = name.firstIndex(where: { $0 == "(" || $0 == "[" }) {
            let closer: Character = name[open] == "(" ? ")" : "]"
            guard let close = name[open...].firstIndex(of: closer) else { break }
            name.removeSubrange(open...close)
        }
        let cleaned = name.replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? url.deletingPathExtension().lastPathComponent : cleaned
    }

    var sortName: String { displayName.lowercased() }
}
