import Foundation

protocol SessionStoring {
    func loadAll() -> [SavedSession]
    func save(_ sessions: [SavedSession])
}

final class InMemorySessionStore: SessionStoring {
    private var stored: [SavedSession] = []

    init(initial: [SavedSession] = []) {
        self.stored = initial
    }

    func loadAll() -> [SavedSession] {
        stored.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ sessions: [SavedSession]) {
        stored = sessions
    }
}

struct FileSessionStore: SessionStoring {
    let fileURL: URL

    init(fileURL: URL = Self.defaultFileURL) {
        self.fileURL = fileURL
    }

    static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base
            .appendingPathComponent("MovieLLM", isDirectory: true)
            .appendingPathComponent("sessions.json")
    }

    func loadAll() -> [SavedSession] {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? Self.decoder.decode([SavedSession].self, from: data)
        else { return [] }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ sessions: [SavedSession]) {
        let folder = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let data = try Self.encoder.encode(sessions)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            return
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
