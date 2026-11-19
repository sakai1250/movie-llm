import Foundation

/// 推論の深さ。`output_config.effort` に対応する。
enum Effort: String, Sendable {
    case low
    case medium
    case high
}

/// Messages API に送る1回分のリクエスト内容。
struct ClaudeRequest {
    var model: ClaudeModel
    var system: String
    var turns: [ChatTurn]
    var maxTokens: Int
    var effort: Effort
    /// 指定すると構造化出力（`output_config.format`）で JSON を返させる。
    var jsonSchema: [String: Any]?

    init(
        model: ClaudeModel,
        system: String,
        turns: [ChatTurn],
        maxTokens: Int,
        effort: Effort,
        jsonSchema: [String: Any]? = nil
    ) {
        self.model = model
        self.system = system
        self.turns = turns
        self.maxTokens = maxTokens
        self.effort = effort
        self.jsonSchema = jsonSchema
    }
}

/// Claude Messages API（https://api.anthropic.com/v1/messages）の HTTP 仕様をまとめたもの。
/// Swift 公式 SDK がないため URLSession で直接呼び出す。
enum ClaudeAPI {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    /// refusal 時にサーバー側で別モデルへ再実行する機能のベータ識別子。
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    static func makeURLRequest(_ request: ClaudeRequest, apiKey: String) throws -> URLRequest {
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "accept")
        if request.model.supportsServerFallback {
            urlRequest.setValue(fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        urlRequest.httpBody = try JSONSerialization.data(
            withJSONObject: body(for: request),
            options: [.sortedKeys]
        )
        return urlRequest
    }

    static func body(for request: ClaudeRequest) -> [String: Any] {
        var outputConfig: [String: Any] = ["effort": request.effort.rawValue]
        if let schema = request.jsonSchema {
            outputConfig["format"] = ["type": "json_schema", "schema": schema] as [String: Any]
        }

        var body: [String: Any] = [
            "model": request.model.rawValue,
            "max_tokens": request.maxTokens,
            "stream": true,
            "system": request.system,
            "messages": request.turns.map { ["role": $0.role.rawValue, "content": $0.text] },
            "output_config": outputConfig,
        ]
        if request.model.supportsServerFallback {
            body["fallbacks"] = "default"
        }
        return body
    }
}
