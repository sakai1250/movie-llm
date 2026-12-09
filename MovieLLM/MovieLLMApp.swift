import SwiftUI

@main
struct MovieLLMApp: App {
    @StateObject private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(container)
                .environmentObject(container.llmStatus)
                .environmentObject(container.tutorial)
        }
    }
}
