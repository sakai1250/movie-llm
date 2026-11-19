import Foundation

/// アプリから選べる Claude のモデル。
enum ClaudeModel: String, CaseIterable, Identifiable, Sendable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .opus: return "Claude Opus 5.5"
        case .sonnet: return "Claude Sonnet 5.5"
        case .haiku: return "Claude Haiku 5.5"
        }
    }

    var detail: String {
        switch self {
        case .opus: return "いちばん賢い。おすすめ向き（標準）"
        case .sonnet: return "速さと賢さのバランス型"
        case .haiku: return "最速・低コスト。気軽な雑談向き"
        }
    }

    /// サーバー側の refusal フォールバックを使えるか。
    /// Haiku 5.5 にはサーバー側フォールバックがなく、`fallbacks` を送ると拒否されるため送らない。
    var supportsServerFallback: Bool {
        switch self {
        case .opus, .sonnet: return true
        case .haiku: return false
        }
    }
}
