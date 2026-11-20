import Foundation
import FoundationModels

/// iOS 26 の Foundation Models フレームワーク（Apple Intelligence の端末内モデル）を使う実装。
/// 推論はすべて端末の中で行われ、字幕の内容は外部に送られない。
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

    func respond(system: String, prompt: String, maxTokens: Int) async throws -> String {
        try ensureAvailable()
        do {
            // 指示ごとに新しいセッションを使い、前の字幕が文脈に残らないようにする。
            let session = LanguageModelSession(instructions: system)
            let response = try await session.respond(to: prompt, options: options(maxTokens))
            return response.content
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LLMError.from(error)
        }
    }

    func stream(system: String, prompt: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try ensureAvailable()
                    let session = LanguageModelSession(instructions: system)
                    for try await snapshot in session.streamResponse(to: prompt, options: options(maxTokens)) {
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

    /// 抽出は事実の書き写しなので、温度は低くして揺れを抑える。
    private func options(_ maxTokens: Int) -> GenerationOptions {
        GenerationOptions(temperature: 0.2, maximumResponseTokens: maxTokens)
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
