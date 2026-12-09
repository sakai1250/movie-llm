import SwiftUI

struct RootView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var status: LLMStatus
    @EnvironmentObject private var tutorial: TutorialController
    @Environment(\.scenePhase) private var scenePhase
    @State private var showHistory = ProcessInfo.processInfo.environment["APPSTORE_SCENE"] == "4"
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ExtractView(viewModel: container.extract)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            showHistory = true
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                                .spotlightTarget(.history)
                        }
                        .accessibilityLabel("履歴")

                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("設定")
                    }
                }
        }
        .overlay {
            if tutorial.isPresented {
                SpotlightTutorialOverlay()
            }
        }
        .sheet(isPresented: $showHistory) {
            HistoryView(viewModel: container.extract)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(onReplayTutorial: replayTutorial)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            if !showHistory && !showSettings && !container.extract.hasConversation {
                tutorial.startIfNeeded()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                status.refresh()
            }
        }
    }

    private func replayTutorial() {
        if container.extract.hasConversation {
            container.extract.newConversation()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            tutorial.show()
        }
    }
}
