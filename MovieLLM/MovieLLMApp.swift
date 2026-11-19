import SwiftUI

@main
struct MovieLLMApp: App {
    @StateObject private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(container)
                .environmentObject(container.settings)
                .environmentObject(container.watchlist)
                .environmentObject(container.router)
                .environmentObject(container.llmStatus)
        }
    }
}
