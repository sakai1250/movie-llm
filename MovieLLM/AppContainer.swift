import Foundation

@MainActor
final class AppContainer: ObservableObject {
    let ai: AISettings
    let llmStatus: LLMStatus
    let extract: ExtractViewModel
    let tutorial: TutorialController

    init() {
        let ai = AISettings()
        let status = LLMStatus(llm: ai.currentLLM)
        ai.onChange = { [weak status] in status?.refresh() }
        self.ai = ai
        self.llmStatus = status
        self.extract = ExtractViewModel(
            llm: ai.currentLLM,
            web: WebPageService(),
            speech: SpeechMediaTranscriber(),
            video: ai.videoReader,
            sessions: FileSessionStore()
        )
        self.tutorial = TutorialController()
    }
}
