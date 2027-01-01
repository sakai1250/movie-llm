import Foundation

enum GeminiError: LocalizedError, Equatable {
    case missingKey
    case invalidKey
    case billing
    case forbidden
    case modelNotFound
    case rateLimited
    case overloaded
    case blocked
    case tooLong
    case empty
    case network(String)
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "「設定」で Gemini の API キーを保存してください。"
        case .invalidKey:
            return "Gemini の API キーが無効です。「設定」で正しいキーを保存してください。"
        case .billing:
            return "Gemini API の支払い設定に問題があります。Google AI Studio で確認してください。"
        case .forbidden:
            return "この API キーでは動画を読めませんでした。キーの権限と、動画が公開されているかを確認してください。"
        case .modelNotFound:
            return "選んだ Gemini のモデルを利用できません。「設定」で別のモデルを選んでください。"
        case .rateLimited:
            return "Gemini API の利用上限に達しました。無料枠で読める動画は 1 日 8 時間分までです。しばらくしてからお試しください。"
        case .overloaded:
            return "Gemini が混み合っています。少し待ってからお試しください。"
        case .blocked:
            return "Gemini がこの動画の内容を返しませんでした。YouTube で文字起こしを開いて、「文章」に貼り付けてください。"
        case .tooLong:
            return "動画が長すぎて最後まで読み取れませんでした。短い動画でお試しください。"
        case .empty:
            return "Gemini から動画の内容を受け取れませんでした。もう一度お試しください。"
        case let .network(message):
            return "Gemini に接続できませんでした（\(message)）。"
        case let .rejected(message):
            return "Gemini が動画を読めませんでした（\(message)）。限定公開や非公開の動画は読めません。"
        }
    }

    /// Google answers in two shapes. The documented one is `{"error":{"code":"authentication","message":…}}`.
    /// The one seen on 2027-01-02 for an invalid key is HTTP 400 with a number in `code`, the name in `status`,
    /// the cause in `details[].reason`, and the whole object wrapped in an array.
    static func from(status: Int, body: Data) -> GeminiError {
        var json = try? JSONSerialization.jsonObject(with: body)
        if let list = json as? [Any] { json = list.first }
        guard let error = (json as? [String: Any])?["error"] as? [String: Any] else {
            return from(code: nil, status: status, message: nil)
        }
        let reason = (error["details"] as? [[String: Any]])?.compactMap { $0["reason"] as? String }.first
        let code = reason ?? (error["code"] as? String) ?? (error["status"] as? String)
        return from(code: code, status: status, message: error["message"] as? String)
    }

    /// The HTTP status is used when the code is unknown.
    static func from(code: String?, status: Int, message: String?) -> GeminiError {
        switch code?.lowercased() {
        case "authentication", "unauthenticated", "api_key_invalid", "api_key_expired": return .invalidKey
        case "payment_required": return .billing
        case "permission_denied": return .forbidden
        case "model_not_found": return .modelNotFound
        case "rate_limit_exceeded", "quota_exceeded", "too_many_requests", "resource_exhausted": return .rateLimited
        case "safety", "recitation", "prohibited_content", "blocklist", "content_blocked": return .blocked
        case "api_error", "service_unavailable", "deadline_exceeded", "unavailable", "internal": return .overloaded
        case "not_found": return .rejected(message ?? "not_found")
        default: break
        }
        switch status {
        case 401: return .invalidKey
        case 402: return .billing
        case 403: return .forbidden
        case 404: return .modelNotFound
        case 429: return .rateLimited
        case 500...: return .overloaded
        default: return .rejected(message ?? code ?? "HTTP \(status)")
        }
    }

    static func wrap(_ error: Error) -> Error {
        if Task.isCancelled { return CancellationError() }
        if let urlError = error as? URLError {
            return urlError.code == .cancelled ? CancellationError() : GeminiError.network(urlError.localizedDescription)
        }
        return error
    }
}
