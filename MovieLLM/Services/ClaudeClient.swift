import Foundation

protocol ClaudeServicing {
    /// ストリーミングで応答を受け取る。購読を止める（タスクをキャンセルする）と通信も止まる。
    func stream(_ request: ClaudeRequest) -> AsyncThrowingStream<ClaudeStreamEvent, Error>
}

struct ClaudeCompletion: Equatable {
    let text: String
    let stopReason: String?
}

extension ClaudeServicing {
    /// 最後まで受け取ってまとめて返す（JSON を返させるときなどに使う）。
    func complete(_ request: ClaudeRequest) async throws -> ClaudeCompletion {
        var text = ""
        var stopReason: String?
        for try await event in stream(request) {
            switch event {
            case let .text(chunk):
                text += chunk
            case let .stop(reason):
                stopReason = reason
            case let .failure(message):
                throw ClaudeError.stream(message)
            }
        }
        return ClaudeCompletion(text: text, stopReason: stopReason)
    }
}

final class ClaudeClient: ClaudeServicing {
    private let session: URLSession
    private let secrets: SecretStore

    init(secrets: SecretStore, session: URLSession? = nil) {
        self.secrets = secrets
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            // ストリーミングでは「次のデータが届くまでの待ち時間」。考え込む時間を見込んで長めにする。
            configuration.timeoutIntervalForRequest = 120
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    func stream(_ request: ClaudeRequest) -> AsyncThrowingStream<ClaudeStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { [self] in
                do {
                    guard let apiKey = secrets.read(.anthropic), !apiKey.isEmpty else {
                        throw ClaudeError.missingAPIKey
                    }
                    let urlRequest = try ClaudeAPI.makeURLRequest(request, apiKey: apiKey)
                    let (bytes, response) = try await session.bytes(for: urlRequest)
                    guard let http = response as? HTTPURLResponse else {
                        throw ClaudeError.invalidResponse
                    }
                    guard http.statusCode == 200 else {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line
                            if body.count > 4000 { break }
                        }
                        throw ClaudeError.from(status: http.statusCode, body: body)
                    }
                    for try await line in bytes.lines {
                        guard let event = SSEParser.parse(line: line) else { continue }
                        if case let .failure(message) = event {
                            throw ClaudeError.stream(message)
                        }
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    if Task.isCancelled || error is CancellationError {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: ClaudeError.wrap(error))
                    }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
