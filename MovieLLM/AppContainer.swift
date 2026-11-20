import Foundation

/// アプリ全体で共有する部品をまとめて作る。
@MainActor
final class AppContainer: ObservableObject {
    let llmStatus: LLMStatus
    let extract: ExtractViewModel

    init() {
        let llm = AppleIntelligenceLLM()
        self.llmStatus = LLMStatus(llm: llm)
        self.extract = ExtractViewModel(
            llm: llm, youtube: YouTubeTranscriptService(), web: WebPageService(), speech: SpeechMediaTranscriber()
        )
    }
}
