import Foundation

/// 端末内の言語モデルが今使えるか。
enum LLMAvailability: Equatable, Sendable {
    case available
    case unavailable(LLMUnavailableReason)
}

enum LLMUnavailableReason: Equatable, Sendable {
    /// この端末は Apple Intelligence に対応していない（恒久的）
    case deviceNotEligible
    /// 設定で Apple Intelligence がオフ
    case appleIntelligenceNotEnabled
    /// モデルのダウンロード中など。時間がたてば使えるようになる
    case modelNotReady
    case unsupportedLanguage
    case unknown

    var title: String {
        switch self {
        case .deviceNotEligible: return "この端末は対応していません"
        case .appleIntelligenceNotEnabled: return "Apple Intelligence がオフです"
        case .modelNotReady: return "AIモデルを準備中です"
        case .unsupportedLanguage: return "この言語に対応していません"
        case .unknown: return "AIを利用できません"
        }
    }

    var guidance: String {
        switch self {
        case .deviceNotEligible:
            return "このアプリは、端末の中で動く Apple Intelligence を使います。iPhone 15 Pro 以降など、対応した端末が必要です。"
        case .appleIntelligenceNotEnabled:
            return "「設定」アプリの「Apple Intelligence と Siri」で Apple Intelligence をオンにしてください。"
        case .modelNotReady:
            return "端末内のモデルをダウンロード中かもしれません。Wi-Fi と充電につないで、しばらくしてからもう一度開いてください。"
        case .unsupportedLanguage:
            return "「設定」アプリの「Apple Intelligence と Siri」で、日本語など対応している言語を選んでください。"
        case .unknown:
            return "端末の設定を確認して、もう一度お試しください。"
        }
    }
}

enum LLMError: LocalizedError, Equatable {
    case unavailable(LLMUnavailableReason)
    /// 端末内モデルの文脈（入力＋出力で約4,000トークン）を超えた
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
            return "会話が長くなりすぎました。右上の「新しい会話」で切り替えてください。"
        case .guardrail:
            return "端末内AIの安全フィルタにより、この内容には答えられませんでした。言い方を変えてお試しください。"
        case .unsupportedLanguage:
            return "端末内AIがこの言語に対応していません。「設定」アプリの「Apple Intelligence と Siri」で言語を確認してください。"
        case .modelNotReady:
            return "AIモデルがまだ使えません。しばらくしてからもう一度お試しください。"
        case .busy:
            return "AIが別の処理をしています。少し待ってからもう一度お試しください。"
        case .decoding:
            return "AIの回答を読み取れませんでした。もう一度お試しください。"
        case let .other(message):
            return "AIの処理に失敗しました: \(message)"
        }
    }
}

/// 端末内で動く言語モデル。実装は `AppleIntelligenceLLM`、テストでは差し替える。
protocol LocalLLM {
    var availability: LLMAvailability { get }

    /// 会話への返答をストリーミングで返す。各要素は「ここまでに生成された全文」で、差分ではない。
    func streamChat(system: String, prompt: String) -> AsyncThrowingStream<String, Error>

    /// 条件に合う映画の推薦を、型どおりの形で返す。
    func recommend(system: String, prompt: String) async throws -> RecommendationResponse
}

/// 利用可否を画面に伝える。モデルの準備完了や設定変更に追いつくよう、画面が開くたびに `refresh()` する。
@MainActor
final class LLMStatus: ObservableObject {
    @Published private(set) var availability: LLMAvailability

    private let llm: LocalLLM

    init(llm: LocalLLM) {
        self.llm = llm
        self.availability = llm.availability
    }

    var isAvailable: Bool { availability == .available }

    func refresh() {
        availability = llm.availability
    }
}

/// 端末内モデルは文脈が約4,000トークンと短いため、会話の履歴は文字数で切り詰めて1つのプロンプトにまとめる。
enum PromptBuilder {
    /// - Parameters:
    ///   - history: 最後の要素が今回のユーザーの質問になっている会話
    ///   - maxCharacters: プロンプト全体のおおよその文字数の上限
    ///   - perTurnLimit: 過去の1発言あたりの文字数の上限（長い返答は途中で切る）
    static func chatPrompt(history: [ChatTurn], maxCharacters: Int, perTurnLimit: Int = 400) -> String {
        guard let latest = history.last else { return "" }
        let latestText = clip(latest.text, to: maxCharacters)
        var remaining = maxCharacters - latestText.count

        // 新しい発言から順に、入る分だけ詰める。
        var lines: [String] = []
        for turn in history.dropLast().reversed() {
            let label = turn.role == .user ? "ユーザー" : "シネマ"
            let line = "\(label): \(clip(turn.text, to: perTurnLimit))"
            guard line.count <= remaining else { break }
            lines.append(line)
            remaining -= line.count
        }
        guard !lines.isEmpty else { return latestText }

        return "これまでの会話:\n"
            + lines.reversed().joined(separator: "\n")
            + "\n\nユーザーの最新の質問:\n"
            + latestText
    }

    private static func clip(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "…"
    }
}
