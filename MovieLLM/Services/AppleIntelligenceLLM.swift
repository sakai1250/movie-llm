import Foundation
import FoundationModels

struct AppleIntelligenceLLM: LLMClient {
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
    static func from(_ error: Error) -> LLMError {
        if let error = error as? LLMError { return error }
        guard let error = error as? LanguageModelSession.GenerationError else {
            return .other(error.localizedDescription)
        }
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
}
