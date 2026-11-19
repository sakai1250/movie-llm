import XCTest
@testable import MovieLLM

final class ClaudeClientTests: XCTestCase {
    private let request = ClaudeRequest(
        model: .opus,
        system: "s",
        turns: [ChatTurn(role: .user, text: "q")],
        maxTokens: 100,
        effort: .low
    )

    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeClient(apiKey: String? = "sk-ant-test") -> ClaudeClient {
        var values: [SecretAccount: String] = [:]
        if let apiKey {
            values[.anthropic] = apiKey
        }
        return ClaudeClient(secrets: InMemorySecretStore(values), session: StubURLProtocol.makeSession())
    }

    private let sse = """
    event: message_start
    data: {"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","content":[]}}

    event: content_block_start
    data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

    event: content_block_delta
    data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"こん"}}

    event: content_block_delta
    data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"にちは"}}

    event: content_block_stop
    data: {"type":"content_block_stop","index":0}

    event: message_delta
    data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":3}}

    event: message_stop
    data: {"type":"message_stop"}

    """

    func testStreamsTextAndStopReason() async throws {
        let body = sse
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!), Data(body.utf8))
        }

        var events: [ClaudeStreamEvent] = []
        for try await event in makeClient().stream(request) {
            events.append(event)
        }
        XCTAssertEqual(events, [.text("こん"), .text("にちは"), .stop("end_turn")])
    }

    func testCompleteConcatenatesText() async throws {
        let body = sse
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!), Data(body.utf8))
        }
        let completion = try await makeClient().complete(request)
        XCTAssertEqual(completion, ClaudeCompletion(text: "こんにちは", stopReason: "end_turn"))
    }

    func testSendsAPIKeyHeader() async throws {
        let body = sse
        var seenKey: String?
        StubURLProtocol.handler = { request in
            seenKey = request.value(forHTTPHeaderField: "x-api-key")
            return (StubURLProtocol.response(url: request.url!), Data(body.utf8))
        }
        _ = try await makeClient(apiKey: "sk-ant-abc").complete(request)
        XCTAssertEqual(seenKey, "sk-ant-abc")
    }

    func testMissingAPIKeyThrowsBeforeAnyRequest() async {
        var called = false
        StubURLProtocol.handler = { request in
            called = true
            return (StubURLProtocol.response(url: request.url!), Data())
        }
        do {
            _ = try await makeClient(apiKey: nil).complete(request)
            XCTFail("エラーになるはず")
        } catch {
            XCTAssertEqual(error as? ClaudeError, .missingAPIKey)
        }
        XCTAssertFalse(called)
    }

    func testHTTPErrorIsMappedWithMessage() async {
        let errorBody = #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!, status: 401), Data(errorBody.utf8))
        }
        do {
            _ = try await makeClient().complete(request)
            XCTFail("エラーになるはず")
        } catch {
            XCTAssertEqual(
                error as? ClaudeError,
                .http(status: 401, type: "authentication_error", message: "invalid x-api-key")
            )
            XCTAssertTrue(error.localizedDescription.contains("APIキー"))
        }
    }

    func testErrorEventInsideStreamThrows() async {
        let body = #"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!), Data(body.utf8))
        }
        do {
            _ = try await makeClient().complete(request)
            XCTFail("エラーになるはず")
        } catch {
            XCTAssertEqual(error as? ClaudeError, .stream("Overloaded"))
        }
    }

    func testErrorMessagesAreJapaneseAndDistinct() {
        let statuses = [401, 403, 404, 429, 500, 529]
        let messages = statuses.map {
            ClaudeError.http(status: $0, type: nil, message: nil).localizedDescription
        }
        XCTAssertEqual(Set(messages).count, 5) // 500 と 529 は同じ案内
        XCTAssertEqual(messages[4], messages[5])
    }
}
