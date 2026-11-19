import Foundation
@testable import MovieLLM

/// 台本どおりに返す、テスト用の端末内 LLM。
final class FakeLLM: LocalLLM {
    enum Step {
        /// ここまでの全文（スナップショット）を流す
        case snapshot(String)
        /// エラーで終わる
        case fail(Error)
        /// 終わらずに待ち続ける（キャンセルの確認用）
        case hang
    }

    var availability: LLMAvailability = .available
    /// streamChat が呼ばれるたびに、先頭の台本を1つ使う。
    var chatScripts: [[Step]] = []
    var recommendResult: Result<RecommendationResponse, Error> = .success(
        RecommendationResponse(summary: "", recommendations: [])
    )

    private(set) var chatPrompts: [String] = []
    private(set) var recommendPrompts: [String] = []

    func streamChat(system: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        chatPrompts.append(prompt)
        let script = chatScripts.isEmpty ? [] : chatScripts.removeFirst()
        return AsyncThrowingStream { continuation in
            for step in script {
                switch step {
                case let .snapshot(text):
                    continuation.yield(text)
                case let .fail(error):
                    continuation.finish(throwing: error)
                    return
                case .hang:
                    return
                }
            }
            continuation.finish()
        }
    }

    func recommend(system: String, prompt: String) async throws -> RecommendationResponse {
        recommendPrompts.append(prompt)
        return try recommendResult.get()
    }
}

/// 条件を満たすまで（最大 timeout 秒）、メインアクターを手放しながら待つ。
@MainActor
func waitUntil(timeout: TimeInterval = 3, _ condition: @MainActor () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}

func makeMovie(
    title: String = "インセプション",
    originalTitle: String = "Inception",
    year: Int = 2010
) -> MovieRecommendation {
    MovieRecommendation(
        title: title, originalTitle: originalTitle, year: year,
        director: "クリストファー・ノーラン", genres: ["SF"], runtimeMinutes: 148, reason: "夢の中の夢。"
    )
}
