import Foundation

enum ChatRole: String, Equatable, Sendable {
    case user
    case assistant
}

/// 画面に表示するチャットの1メッセージ。
struct ChatMessage: Identifiable, Equatable, Sendable {
    let id: UUID
    let role: ChatRole
    var text: String

    init(id: UUID = UUID(), role: ChatRole, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }
}

/// 端末内モデルに渡す1ターン。
struct ChatTurn: Equatable, Sendable {
    let role: ChatRole
    let text: String

    /// 表示用メッセージ列をターン列に変換する。
    /// - 空のメッセージは捨てる
    /// - 同じ役割が連続したら1つにまとめる（エラー後の再送で起こりうる）
    /// - 先頭は必ず user にする
    static func build<S: Sequence>(from messages: S) -> [ChatTurn] where S.Element == ChatMessage {
        var turns: [ChatTurn] = []
        for message in messages {
            let text = message.text.trimmed
            guard !text.isEmpty else { continue }
            if let last = turns.last, last.role == message.role {
                turns[turns.count - 1] = ChatTurn(role: last.role, text: last.text + "\n\n" + text)
            } else {
                turns.append(ChatTurn(role: message.role, text: text))
            }
        }
        while let first = turns.first, first.role == .assistant {
            turns.removeFirst()
        }
        return turns
    }
}
