import Foundation
@testable import MovieLLM

final class FakeLLM: LocalLLM {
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

struct FakeFetcher: TranscriptFetching {
    var result: Result<Transcript, Error>

    func transcript(videoID: String) async throws -> Transcript {
        try result.get()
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

@MainActor
func waitUntil(timeout: TimeInterval = 3, _ condition: @MainActor () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}
