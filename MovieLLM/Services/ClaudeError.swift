import Foundation

enum ClaudeError: LocalizedError, Equatable {
    case missingAPIKey
    case http(status: Int, type: String?, message: String?)
    case stream(String)
    case transport(String)
    case invalidResponse
    case decoding

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "APIキーが未設定です。設定タブでAnthropicのAPIキーを入力してください。"
        case let .http(status, _, message):
            switch status {
            case 401:
                return "APIキーが無効です。設定タブで正しいキーを入力してください。"
            case 403:
                return "このAPIキーでは利用できません（権限や地域の制限の可能性があります）。"
            case 404:
                return "選択中のモデルが見つかりません。設定タブで別のモデルを選んでください。"
            case 413:
                return "送信する内容が大きすぎます。会話をリセットしてからお試しください。"
            case 429:
                return "リクエストが多すぎます。しばらく待ってからもう一度お試しください。"
            case 500...599:
                return "Anthropic側が混み合っています。少し待ってからもう一度お試しください。"
            default:
                if let message, !message.isEmpty {
                    return "リクエストが拒否されました（HTTP \(status)）: \(message)"
                }
                return "リクエストが拒否されました（HTTP \(status)）。"
            }
        case let .stream(message):
            return "応答の途中でエラーが発生しました: \(message)"
        case let .transport(message):
            return "通信に失敗しました: \(message)"
        case .invalidResponse:
            return "サーバーから想定外の応答が返りました。"
        case .decoding:
            return "AIの回答を読み取れませんでした。もう一度お試しください。"
        }
    }

    /// HTTP エラー本文（`{"type":"error","error":{"type":...,"message":...}}`）から作る。
    static func from(status: Int, body: String) -> ClaudeError {
        struct Envelope: Decodable {
            struct Detail: Decodable {
                let type: String?
                let message: String?
            }
            let error: Detail?
        }
        let detail = body.data(using: .utf8)
            .flatMap { try? JSONDecoder().decode(Envelope.self, from: $0) }?
            .error
        return .http(status: status, type: detail?.type, message: detail?.message)
    }

    /// URLSession などが投げたエラーをアプリ用のエラーに変換する。
    static func wrap(_ error: Error) -> ClaudeError {
        if let error = error as? ClaudeError { return error }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return .transport("インターネットに接続できません。")
            case .timedOut:
                return .transport("接続がタイムアウトしました。")
            default:
                return .transport(urlError.localizedDescription)
            }
        }
        return .transport(error.localizedDescription)
    }
}
