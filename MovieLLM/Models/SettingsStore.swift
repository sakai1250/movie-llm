import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    @Published var model: ClaudeModel {
        didSet { defaults.set(model.rawValue, forKey: Self.modelKey) }
    }
    @Published private(set) var hasAPIKey: Bool
    @Published private(set) var hasTMDBKey: Bool

    private let secrets: SecretStore
    private let defaults: UserDefaults
    private static let modelKey = "selectedModel"

    init(secrets: SecretStore, defaults: UserDefaults = .standard) {
        self.secrets = secrets
        self.defaults = defaults
        self.model = defaults.string(forKey: Self.modelKey).flatMap(ClaudeModel.init(rawValue:)) ?? .opus
        self.hasAPIKey = !(secrets.read(.anthropic) ?? "").isEmpty
        self.hasTMDBKey = !(secrets.read(.tmdb) ?? "").isEmpty
    }

    func saveAPIKey(_ rawValue: String) throws {
        let value = rawValue.trimmed
        guard !value.isEmpty else { return }
        try secrets.write(value, for: .anthropic)
        hasAPIKey = true
    }

    func deleteAPIKey() {
        secrets.delete(.anthropic)
        hasAPIKey = false
    }

    func saveTMDBKey(_ rawValue: String) throws {
        let value = rawValue.trimmed
        guard !value.isEmpty else { return }
        try secrets.write(value, for: .tmdb)
        hasTMDBKey = true
    }

    func deleteTMDBKey() {
        secrets.delete(.tmdb)
        hasTMDBKey = false
    }
}
