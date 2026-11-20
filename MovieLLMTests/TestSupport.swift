import Foundation
@testable import MovieLLM

/// 台本どおりに返す、テスト用の端末内 LLM。
final class FakeLLM: LocalLLM {
    var availability: LLMAvailability = .available
    /// respond の返答を決める。プロンプトを受け取って、返答かエラーを返す。
    var respondHandler: (String) async throws -> String = { _ in "" }
    /// stream が流す「ここまでの全文」の列を決める。
    var streamHandler: (String) -> [String] = { _ in [] }
    var streamError: Error?

    private(set) var respondPrompts: [String] = []
    private(set) var streamPrompts: [String] = []

    func respond(system: String, prompt: String, maxTokens: Int) async throws -> String {
        respondPrompts.append(prompt)
        return try await respondHandler(prompt)
    }

    func stream(system: String, prompt: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        streamPrompts.append(prompt)
        let snapshots = streamHandler(prompt)
        let error = streamError
        return AsyncThrowingStream { continuation in
            for snapshot in snapshots { continuation.yield(snapshot) }
            continuation.finish(throwing: error)
        }
    }
}

/// YouTube の字幕取得を差し替える。
struct FakeFetcher: TranscriptFetching {
    var result: Result<Transcript, Error>
    func transcript(videoID: String) async throws -> Transcript { try result.get() }
}

/// Web ページの取得を差し替える。取得した URL を記録する。
final class FakeWebFetcher: WebPageFetching {
    var result: Result<Transcript, Error> = .success(Transcript(segments: ["ページの本文"]))
    private(set) var requested: [URL] = []
    func page(url: URL) async throws -> Transcript {
        requested.append(url)
        return try result.get()
    }
}

/// 音声認識を差し替える。文字起こしを頼まれたファイルを記録する。
final class FakeSpeech: MediaTranscribing {
    var result: Result<Transcript, Error> = .success(Transcript(segments: ["文字起こしの結果"]))
    private(set) var requested: [URL] = []
    func transcribe(fileURL: URL) async throws -> Transcript {
        requested.append(fileURL)
        return try result.get()
    }
}

/// 条件を満たすまで（最大 timeout 秒）、メインアクターを手放しながら待つ。
@MainActor
func waitUntil(timeout: TimeInterval = 3, _ condition: @MainActor () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}
