import Foundation
import FoundationModels

// MARK: - 構造化出力（Guided Generation）

/// 端末内モデルに、この型どおりの形で出力させる。属性の説明（description）はモデルへの指示にもなる。
/// 属性は宣言した順に生成される。
@Generable
struct GeneratedMovie {
    @Guide(description: "日本で一般的な邦題")
    var title: String

    @Guide(description: "原題。邦画は日本語のタイトルのまま")
    var originalTitle: String

    @Guide(description: "初公開年（西暦4桁）", .range(1900...2030))
    var year: Int

    @Guide(description: "代表的な監督名")
    var director: String

    @Guide(description: "ジャンル。日本語で1〜3個", .maximumCount(3))
    var genres: [String]

    @Guide(description: "上映時間（分）。分からなければ0", .range(0...400))
    var runtimeMinutes: Int

    @Guide(description: "おすすめの理由。ネタバレなしで2文以内")
    var reason: String
}

@Generable
struct GeneratedRecommendations {
    @Guide(description: "今回の選び方の方針を1文で")
    var summary: String

    @Guide(description: "おすすめの映画。ちょうど5本", .count(5))
    var recommendations: [GeneratedMovie]
}

extension GeneratedRecommendations {
    func toResponse() -> RecommendationResponse {
        RecommendationResponse(
            summary: summary,
            recommendations: recommendations.map {
                MovieRecommendation(
                    title: $0.title,
                    originalTitle: $0.originalTitle,
                    year: $0.year,
                    director: $0.director,
                    genres: $0.genres,
                    runtimeMinutes: $0.runtimeMinutes,
                    reason: $0.reason
                )
            }
        )
    }
}

// MARK: - Apple Foundation Models

/// iOS 26 の Foundation Models フレームワーク（Apple Intelligence の端末内モデル）を使う実装。
/// 推論はすべて端末の中で行われ、会話の内容は外部に送られない。
struct AppleIntelligenceLLM: LocalLLM {
    var availability: LLMAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case let .unavailable(reason):
            switch reason {
            case .deviceNotEligible: return .unavailable(.deviceNotEligible)
            case .appleIntelligenceNotEnabled: return .unavailable(.appleIntelligenceNotEnabled)
            case .modelNotReady: return .unavailable(.modelNotReady)
            @unknown default: return .unavailable(.unknown)
            }
        }
    }

    func streamChat(system: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try ensureAvailable()
                    // 履歴は PromptBuilder で自前でまとめるので、リクエストごとに新しいセッションを使う。
                    let session = LanguageModelSession(instructions: system)
                    let options = GenerationOptions(temperature: 0.7, maximumResponseTokens: 900)
                    for try await snapshot in session.streamResponse(to: prompt, options: options) {
                        continuation.yield(snapshot.content)
                    }
                    continuation.finish()
                } catch {
                    if Task.isCancelled || error is CancellationError {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: LLMError.from(error))
                    }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func recommend(system: String, prompt: String) async throws -> RecommendationResponse {
        try ensureAvailable()
        do {
            let session = LanguageModelSession(instructions: system)
            let options = GenerationOptions(temperature: 0.7, maximumResponseTokens: 1500)
            let response = try await session.respond(
                to: prompt,
                generating: GeneratedRecommendations.self,
                options: options
            )
            return response.content.toResponse()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LLMError.from(error)
        }
    }

    private func ensureAvailable() throws {
        if case let .unavailable(reason) = availability {
            throw LLMError.unavailable(reason)
        }
    }
}

extension LLMError {
    /// Foundation Models のエラーを、画面に出せる案内つきのエラーに変換する。
    static func from(_ error: Error) -> LLMError {
        if let error = error as? LLMError { return error }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize:
                return .contextTooLong
            case .guardrailViolation, .refusal:
                return .guardrail
            case .unsupportedLanguageOrLocale:
                return .unsupportedLanguage
            case .assetsUnavailable:
                return .modelNotReady
            case .rateLimited, .concurrentRequests:
                return .busy
            case .decodingFailure, .unsupportedGuide:
                return .decoding
            @unknown default:
                return .other(error.localizedDescription)
            }
        }
        return .other(error.localizedDescription)
    }
}
