import SwiftUI

struct RootView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var status: LLMStatus
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $router.selectedTab) {
            NavigationStack {
                ChatView(viewModel: container.chat)
            }
            .tabItem { Label("相談", systemImage: "bubble.left.and.bubble.right.fill") }
            .tag(AppTab.chat)

            NavigationStack {
                DiscoverView(viewModel: container.discover)
            }
            .tabItem { Label("探す", systemImage: "sparkles") }
            .tag(AppTab.discover)

            NavigationStack {
                WatchlistView()
            }
            .tabItem { Label("ウォッチリスト", systemImage: "bookmark.fill") }
            .tag(AppTab.watchlist)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("設定", systemImage: "gearshape.fill") }
            .tag(AppTab.settings)
        }
        .onChange(of: scenePhase) { _, phase in
            // 設定アプリで Apple Intelligence をオンにして戻ったときなどに、状態を取り直す。
            if phase == .active { status.refresh() }
        }
    }
}
