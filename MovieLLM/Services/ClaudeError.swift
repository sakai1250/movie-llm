import Foundation

enum ClaudeError: LocalizedError, Equatable {
    case invalidKey
    case billing
    case spendLimit
    case forbidden
    case modelNotFound
    case tooLarge
    case rateLimited
    case overloaded
    case interrupted
    case network(String)
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .invalidKey:
            return "Claude の API キーが無効です。「設定」で正しいキーを保存してください。"
        case .billing:
            return "Claude API の残高か支払い方法に問題があります。Claude Console で確認してください。"
        case .spendLimit:
            return "Claude API の利用上限額に達しました。Claude Console で上限を確認してください。"
        case .forbidden:
            return "この API キーでは利用できません。Claude Console で権限を確認してください。"
        case .modelNotFound:
            return "選んだモデルを利用できません。「設定」で別のモデルを選んでください。"
        case .tooLarge:
            return "文章が長すぎて送信できませんでした。短くしてお試しください。"
        case .rateLimited:
            return "Claude API の利用回数の制限に達しました。しばらくしてからお試しください。"
        case .overloaded:
            return "Claude が混み合っています。少し待ってからお試しください。"
        case .interrupted:
            return "Claude からの応答が途中で切れました。もう一度お試しください。"
        case let .network(message):
            return "Claude に接続できませんでした（\(message)）。"
        case let .rejected(message):
            return "Claude がリクエストを受け付けませんでした（\(message)）。"
        }
    }

    private struct Envelope: Decodable {
        struct Body: Decodable {
            struct Details: Decodable { let error_code: String? }
            let message: String?
            let details: Details?
        }
        let error: Body
    }

    static func from(status: Int, body: Data) -> ClaudeError {
        let error = (try? JSONDecoder().decode(Envelope.self, from: body))?.error
        switch status {
        case 401: return .invalidKey
        case 402: return .billing
        case 403: return .forbidden
        case 404: return .modelNotFound
        case 413: return .tooLarge
        case 429:
            return error?.details?.error_code == "enforced_spend_limit_reached" ? .spendLimit : .rateLimited
        case 500...: return .overloaded
        default: return .rejected(error?.message ?? "HTTP \(status)")
        }
    }

    static func from(type: String) -> ClaudeError {
        switch type {
        case "rate_limit_error": return .rateLimited
        case "overloaded_error", "api_error", "timeout_error": return .overloaded
        default: return .rejected(type)
        }
    }

    static func wrap(_ error: Error) -> Error {
        error is URLError ? ClaudeError.network(error.localizedDescription) : error
    }
}
