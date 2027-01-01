import Foundation
@testable import MovieLLM

final class FakeLLM: LLMClient {
    var availability: LLMAvailability = .available
    var respondHandler: (String) async throws -> String = { _ in "" }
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
            for snapshot in snapshots {
                continuation.yield(snapshot)
            }
            continuation.finish(throwing: error)
        }
    }
}

final class FakeWebFetcher: WebPageFetching {
    var result: Result<Transcript, Error> = .success(Transcript(segments: ["ページの本文"]))
    private(set) var requested: [URL] = []

    func page(url: URL) async throws -> Transcript {
        requested.append(url)
        return try result.get()
    }
}

final class FakeSpeech: MediaTranscribing {
    var result: Result<Transcript, Error> = .success(Transcript(segments: ["文字起こしの結果"]))
    private(set) var requested: [URL] = []

    func transcribe(fileURL: URL) async throws -> Transcript {
        requested.append(fileURL)
        return try result.get()
    }
}

final class FakeVideoReader: YouTubeVideoReading {
    var isReady = true
    var result: Result<Transcript, Error> = .success(Transcript(segments: ["動画で話している内容"]))
    private(set) var requested: [URL] = []

    func transcript(of page: URL) async throws -> Transcript {
        requested.append(page)
        return try result.get()
    }
}

final class MemoryKeyStore: APIKeyStoring {
    var key: String?
    func read() -> String? { key }
    func write(_ key: String) throws { self.key = key }
    func delete() { key = nil }
}

@MainActor
func waitUntil(timeout: TimeInterval = 3, _ condition: @MainActor () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}
