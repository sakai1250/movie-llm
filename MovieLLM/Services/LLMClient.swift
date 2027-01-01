import Foundation

enum LLMAvailability: Equatable, Sendable {
    case available
    case unavailable(LLMUnavailableReason)
}

enum LLMUnavailableReason: Equatable, Sendable {
    case deviceNotEligible
    case appleIntelligenceNotEnabled
    case modelNotReady
    case unsupportedLanguage
    case missingAPIKey
    case unknown

    var title: String {
        switch self {
        case .deviceNotEligible: return "この端末は対応していません"
        case .appleIntelligenceNotEnabled: return "Apple Intelligence がオフです"
        case .modelNotReady: return "モデルを準備中です"
        case .unsupportedLanguage: return "この言語に対応していません"
        case .missingAPIKey: return "API キーが必要です"
        case .unknown: return "モデルを利用できません"
        }
    }

    var guidance: String {
        switch self {
        case .deviceNotEligible:
            return "Apple Intelligence に対応した端末（iPhone 15 Pro 以降など）が必要です。"
        case .appleIntelligenceNotEnabled:
            return "「設定」アプリの「Apple Intelligence と Siri」で Apple Intelligence をオンにしてください。"
        case .modelNotReady:
            return "モデルをダウンロード中かもしれません。Wi-Fi と電源につないで、しばらくしてから開き直してください。"
        case .unsupportedLanguage:
            return "「設定」アプリの「Apple Intelligence と Siri」で対応言語を選んでください。"
        case .missingAPIKey:
            return "「設定」で Claude の API キーを保存してください。"
        case .unknown:
            return "端末の設定を確認してから、もう一度お試しください。"
        }
    }
}

enum LLMError: LocalizedError, Equatable {
    case unavailable(LLMUnavailableReason)
    case contextTooLong
    case guardrail
    case unsupportedLanguage
    case modelNotReady
    case busy
    case decoding
    case other(String)

    var errorDescription: String? {
        switch self {
        case let .unavailable(reason):
            return "\(reason.title)。\(reason.guidance)"
        case .contextTooLong:
            return "文章が長すぎて一度に処理できませんでした。短くしてお試しください。"
        case .guardrail:
            return "安全フィルタにより回答できませんでした。指示の言い方を変えてお試しください。"
        case .unsupportedLanguage:
            return "この言語に対応していません。「設定」アプリの「Apple Intelligence と Siri」で言語を確認してください。"
        case .modelNotReady:
            return "モデルがまだ使えません。しばらくしてからもう一度お試しください。"
        case .busy:
            return "別の処理を実行中です。少し待ってからもう一度お試しください。"
        case .decoding:
            return "応答を読み取れませんでした。もう一度お試しください。"
        case let .other(message):
            return "処理に失敗しました: \(message)"
        }
    }
}

/// How much text one request may carry, and how long its answer may be.
struct LLMLimits: Equatable, Sendable {
    let chunkCharacters: Int
    let noteCharacters: Int
    let sectionMaxTokens: Int
    let finalMaxTokens: Int

    static let onDevice = LLMLimits(
        chunkCharacters: 1100, noteCharacters: 1600, sectionMaxTokens: 500, finalMaxTokens: 900
    )
    /// Thinking counts toward the output limit, so it needs far more room than the visible answer.
    static let cloud = LLMLimits(
        chunkCharacters: 200_000, noteCharacters: 60_000, sectionMaxTokens: 16_000, finalMaxTokens: 16_000
    )
}

protocol LLMClient {
    var availability: LLMAvailability { get }
    var limits: LLMLimits { get }
    func respond(system: String, prompt: String, maxTokens: Int) async throws -> String
    func stream(system: String, prompt: String, maxTokens: Int) -> AsyncThrowingStream<String, Error>
}

extension LLMClient {
    var limits: LLMLimits { .onDevice }
}

@MainActor
final class LLMStatus: ObservableObject {
    @Published private(set) var availability: LLMAvailability

    private let currentLLM: @MainActor () -> LLMClient

    init(llm: @autoclosure @escaping @MainActor () -> LLMClient) {
        self.currentLLM = llm
        self.availability = llm().availability
    }

    var isAvailable: Bool { availability == .available }

    func refresh() {
        availability = currentLLM().availability
    }
}
