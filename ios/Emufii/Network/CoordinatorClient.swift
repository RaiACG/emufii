import Foundation

/// An open room, as listed by the coordinator (`GET /sessions`). Field names follow
/// `parseOpenSession` in the Android app's CoordinatorClient.kt.
struct OpenSession: Identifiable, Decodable, Hashable {
    let code: String
    let romTitle: String?
    let consoleName: String?
    let hostName: String?
    let players: Int
    let ready: Bool
    let ageSeconds: Int

    var id: String { code }
    var console: Console? { Console.fromCoordinator(consoleName) }

    private enum CodingKeys: String, CodingKey {
        case code, players, ready
        case romTitle = "rom_title"
        case consoleName = "console"
        case hostName = "host_name"
        case ageSeconds = "age_s"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decode(String.self, forKey: .code)
        romTitle = try c.decodeIfPresent(String.self, forKey: .romTitle)
        consoleName = try c.decodeIfPresent(String.self, forKey: .consoleName)
        hostName = try c.decodeIfPresent(String.self, forKey: .hostName)
        players = try c.decodeIfPresent(Int.self, forKey: .players) ?? 0
        ready = try c.decodeIfPresent(Bool.self, forKey: .ready) ?? false
        ageSeconds = try c.decodeIfPresent(Int.self, forKey: .ageSeconds) ?? 0
    }
}

enum CoordinatorError: LocalizedError {
    case badStatus(Int)
    case unreachable

    var errorDescription: String? {
        switch self {
        case .badStatus(let code): return "The server answered \(code)."
        case .unreachable: return "The server could not be reached."
        }
    }
}

/// Read-only for now: it lists rooms. Hosting and joining need the lockstep netplay layer
/// (native/lockstep on Android), which is not ported yet.
struct CoordinatorClient {
    var baseURL = URL(string: "https://coord.emufii.xyz")!

    func listSessions() async throws -> [OpenSession] {
        var request = URLRequest(url: baseURL.appendingPathComponent("sessions"))
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw CoordinatorError.unreachable
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw CoordinatorError.badStatus(http.statusCode)
        }
        struct Envelope: Decodable { let sessions: [OpenSession] }
        return try JSONDecoder().decode(Envelope.self, from: data).sessions
    }
}
