import Foundation

enum AppTab: Hashable {
    case chat
    case discover
    case watchlist
    case settings
}

/// タブの切り替えと、他のタブからチャットへ質問を渡す窓口。
@MainActor
final class AppRouter: ObservableObject {
    @Published var selectedTab: AppTab = .chat
    /// チャットが開かれたときに送る質問。送れたら nil に戻す。
    @Published var pendingPrompt: String?

    func ask(about movie: MovieRecommendation) {
        pendingPrompt = Prompts.askAbout(movie)
        selectedTab = .chat
    }
}
