import Foundation

/// ストリーミング応答から取り出す、アプリが使うイベント。
enum ClaudeStreamEvent: Equatable, Sendable {
    /// 本文テキストの差分
    case text(String)
    /// 停止理由（`end_turn` / `max_tokens` / `refusal` など）
    case stop(String)
    /// ストリーム途中で届いた `error` イベントのメッセージ
    case failure(String)
}

/// Server-Sent Events の1行を解釈する。
///
/// `URLSession.AsyncBytes.lines` は空行を返さないため、イベントの区切りには頼らず、
/// 1行ずつ完結している `data: {...}` 行だけを読む（`event:` 行は JSON の `type` と同じ内容なので無視する）。
enum SSEParser {
    private struct Envelope: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let stopReason: String?

            enum CodingKeys: String, CodingKey {
                case type
                case text
                case stopReason = "stop_reason"
            }
        }

        struct ErrorBody: Decodable {
            let type: String?
            let message: String?
        }

        let type: String
        let delta: Delta?
        let error: ErrorBody?
    }

    static func parse(line: String) -> ClaudeStreamEvent? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = String(line.dropFirst("data:".count)).trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, payload != "[DONE]",
              let data = payload.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data)
        else { return nil }

        switch envelope.type {
        case "content_block_delta":
            // thinking_delta や input_json_delta など、本文以外の差分は無視する。
            if envelope.delta?.type == "text_delta", let text = envelope.delta?.text {
                return .text(text)
            }
            return nil
        case "message_delta":
            if let reason = envelope.delta?.stopReason {
                return .stop(reason)
            }
            return nil
        case "error":
            return .failure(envelope.error?.message ?? envelope.error?.type ?? "不明なエラー")
        default:
            return nil
        }
    }
}
