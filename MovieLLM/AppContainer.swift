import Foundation

/// アプリ全体で共有する部品をまとめて作る。
@MainActor
final class AppContainer: ObservableObject {
    let secrets: SecretStore
    let settings: SettingsStore
    let watchlist: WatchlistStore
    let router: AppRouter
    let llmStatus: LLMStatus
    let posters: PosterService
    let chat: ChatViewModel
    let discover: DiscoverViewModel

    init() {
        let secrets = KeychainSecretStore()
        let llm = AppleIntelligenceLLM()

        self.secrets = secrets
        self.settings = SettingsStore(secrets: secrets)
        self.watchlist = WatchlistStore()
        self.router = AppRouter()
        self.llmStatus = LLMStatus(llm: llm)
        self.posters = PosterService(secrets: secrets)
        self.chat = ChatViewModel(llm: llm)
        self.discover = DiscoverViewModel(llm: llm)
    }
}
