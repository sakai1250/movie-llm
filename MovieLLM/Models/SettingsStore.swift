import Foundation

/// 設定。いまは映画ポスター用の TMDB キーだけ（AI は端末内モデルなのでキー不要）。
@MainActor
final class SettingsStore: ObservableObject {
    @Published private(set) var hasTMDBKey: Bool

    private let secrets: SecretStore

    init(secrets: SecretStore) {
        self.secrets = secrets
        self.hasTMDBKey = !(secrets.read(.tmdb) ?? "").isEmpty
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
