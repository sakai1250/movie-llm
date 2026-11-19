import Foundation

/// アプリ全体で共有する部品をまとめて作る。
@MainActor
final class AppContainer: ObservableObject {
    let secrets: SecretStore
    let settings: SettingsStore
    let watchlist: WatchlistStore
    let router: AppRouter
    let claude: ClaudeServicing
    let posters: PosterService
    let chat: ChatViewModel
    let discover: DiscoverViewModel

    init() {
        let secrets = KeychainSecretStore()
        let settings = SettingsStore(secrets: secrets)
        let claude = ClaudeClient(secrets: secrets)

        self.secrets = secrets
        self.settings = settings
        self.watchlist = WatchlistStore()
        self.router = AppRouter()
        self.claude = claude
        self.posters = PosterService(secrets: secrets)
        self.chat = ChatViewModel(client: claude, settings: settings)
        self.discover = DiscoverViewModel(client: claude, settings: settings)
    }
}
