import Foundation

/// The online ranking: the best round per device, language and built-in collection, kept by the server in `server/`.
enum Leaderboard {
    // shortcut: placeholder until the deploy (T4) replaces it with the real workers.dev subdomain.
    static let base = URL(string: "https://aibertyper-ranking.workers.dev")!

    /// The body of `POST /scores`.
    struct Score: Codable, Equatable {
        let device: String
        let name: String
        let lang: String
        let collection: String
        let wpm: Double
        let accuracy: Double
    }

    /// One row of `GET /scores`; device ids never come back.
    struct Row: Decodable {
        let rank: Int
        let name: String
        let wpm: Double
        let accuracy: Double
        let date: String
        let mine: Bool
    }

    /// The top 20, and the device's own row when it is outside them.
    struct Board: Decodable {
        let top: [Row]
        let me: Row?
    }

    /// The score a saved round sends, or nil when it does not count: a name the server refuses (trimmed, 1–24 Unicode
    /// scalars, no control or format characters), a user collection or under 95 % accuracy.
    static func score(name: String, collection: String, device: String, result: RoundResult) -> Score? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...24).contains(name.unicodeScalars.count),
              !name.unicodeScalars.contains(where: { [.control, .format].contains($0.properties.generalCategory) }),
              Collection.builtIn.contains(where: { $0.id == collection }), result.accuracy >= 0.95 else { return nil }
        return Score(device: device, name: name, lang: result.lang.rawValue, collection: collection, wpm: result.wpm, accuracy: result.accuracy)
    }

    /// Fire and forget: a failure changes nothing in the app.
    static func post(_ score: Score) {
        var request = URLRequest(url: base.appendingPathComponent("scores"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(score)
        URLSession.shared.dataTask(with: request).resume()
    }

    static func fetch(lang: Lang, collection: String, device: String?) async throws -> Board {
        var url = URLComponents(url: base.appendingPathComponent("scores"), resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "lang", value: lang.rawValue), URLQueryItem(name: "collection", value: collection)]
            + (device.map { [URLQueryItem(name: "device", value: $0)] } ?? [])
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Board.self, from: data)
    }
}
