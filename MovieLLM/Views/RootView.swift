import SwiftUI

struct RootView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var router: AppRouter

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
    }
}
