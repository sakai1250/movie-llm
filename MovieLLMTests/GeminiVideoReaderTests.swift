import XCTest
@testable import MovieLLM

final class GeminiVideoReaderTests: XCTestCase {
    private let page = URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")!

    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func reader(_ model: GeminiModel = .helium, key: String? = "test-key") -> GeminiVideoReader {
        GeminiVideoReader(model: model, apiKey: key, session: StubURLProtocol.makeSession())
    }

    private func stub(_ body: String, status: Int = 200) {
        StubURLProtocol.handler = { (StubURLProtocol.response(url: $0.url!, status: status), Data(body.utf8)) }
    }

    private func interaction(status: String, text: String?, errors: String = "[]") -> String {
        let output = text.map { #",{"type":"model_output","content":[{"type":"text","text":"\#($0)"}]}"# } ?? ""
        return #"{"id":"v1_x","object":"interaction","status":"\#(status)","errors":\#(errors),"#
            + #""steps":[{"type":"thought","summary":[{"type":"text","text":"考え"}]}\#(output)],"#
            + #""usage":{"total_tokens":79}}"#
    }

    private func assertFailure(_ expected: some Error & Equatable, key: String? = "test-key", line: UInt = #line) async {
        do {
            let transcript = try await reader(key: key).transcript(of: page)
            XCTFail("Expected \(expected), got \(transcript.text)", line: line)
        } catch {
            XCTAssertEqual(String(describing: error), String(describing: expected), line: line)
        }
    }

    func testReturnsSpokenContentAsSegmentsAndIgnoresThoughts() async throws {
        stub(interaction(status: "completed", text: #"玉ねぎを 1 個切ります。\n\n次に炒めます。"#))
        let transcript = try await reader().transcript(of: page)
        XCTAssertEqual(transcript.segments, ["玉ねぎを 1 個切ります。", "次に炒めます。"])
        XCTAssertNil(transcript.title)
    }

    func testReplyWrappedInAnArrayIsRead() async throws {
        stub("[" + interaction(status: "completed", text: "卵を割ります。") + "]")
        let transcript = try await reader().transcript(of: page)
        XCTAssertEqual(transcript.segments, ["卵を割ります。"])
    }

    func testRequestSendsOnlyThePromptAndTheVideoAddressWithoutStoring() throws {
        for model in GeminiModel.allCases {
            let request = try reader(model).interactionRequest(page: page)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
            XCTAssertEqual(request.url?.absoluteString, "https://generativelanguage.googleapis.com/v1beta/interactions")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-key")
            XCTAssertEqual(Set(body.keys), ["model", "store", "input"])
            XCTAssertEqual(body["model"] as? String, model.rawValue)
            XCTAssertEqual(body["store"] as? Bool, false)
            let input = try XCTUnwrap(body["input"] as? [[String: String]])
            XCTAssertEqual(input, [
                ["type": "text", "text": GeminiVideoReader.prompt],
                ["type": "video", "uri": page.absoluteString],
            ])
        }
    }

    func testUnfinishedOrBlockedRepliesAreErrors() async {
        stub(interaction(status: "incomplete", text: "途中まで"))
        await assertFailure(GeminiError.tooLong)
        stub(interaction(status: "completed", text: nil))
        await assertFailure(GeminiError.empty)
        stub(interaction(status: "completed", text: "  "))
        await assertFailure(GeminiError.empty)
        stub(interaction(status: "failed", text: nil))
        await assertFailure(GeminiError.rejected("failed"))
        let blocked = #"[{"code":"https://example.com/errors/recitation","message":"x"}]"#
        stub(interaction(status: "failed", text: "途中まで", errors: blocked))
        await assertFailure(GeminiError.blocked)
        stub("not json")
        await assertFailure(LLMError.decoding)
    }

    private let realInvalidKeyReply = """
    [{"error": {"code": 400, "message": "API key not valid. Please pass a valid API key.",
      "status": "INVALID_ARGUMENT", "details": [
        {"@type": "type.googleapis.com/google.rpc.ErrorInfo", "reason": "API_KEY_INVALID", "domain": "googleapis.com"},
        {"@type": "type.googleapis.com/google.rpc.LocalizedMessage", "locale": "en-US", "message": "API key not valid."}
      ]}}]
    """

    func testHTTPErrors() async {
        func error(_ code: String) -> String { #"{"error":{"code":"\#(code)","message":"m"}}"# }
        let cases: [(Int, String, GeminiError)] = [
            (401, error("authentication"), .invalidKey), (402, error("payment_required"), .billing),
            (403, error("permission_denied"), .forbidden), (404, error("model_not_found"), .modelNotFound),
            (404, error("not_found"), .rejected("m")), (429, error("quota_exceeded"), .rateLimited),
            (429, error("rate_limit_exceeded"), .rateLimited), (400, error("safety"), .blocked),
            (503, error("service_unavailable"), .overloaded), (400, error("invalid_request"), .rejected("m")),
            // The shape Google really returned for an invalid key on 2027-01-02: a number in `code`, inside an array.
            (400, realInvalidKeyReply, .invalidKey),
            (400, #"{"error":{"code":400,"message":"bad","status":"INVALID_ARGUMENT"}}"#, .rejected("bad")),
            (429, #"{"error":{"code":429,"message":"q","status":"RESOURCE_EXHAUSTED"}}"#, .rateLimited),
            (403, #"{"error":{"code":403,"message":"p","status":"PERMISSION_DENIED"}}"#, .forbidden),
            (401, "", .invalidKey), (404, "", .modelNotFound), (500, "", .overloaded), (418, "", .rejected("HTTP 418")),
        ]
        for (status, body, expected) in cases {
            stub(body, status: status)
            await assertFailure(expected)
        }
    }

    func testMissingKeyNeverSendsARequest() async {
        StubURLProtocol.handler = { _ in XCTFail("sent"); throw URLError(.cancelled) }
        XCTAssertFalse(reader(key: nil).isReady)
        await assertFailure(GeminiError.missingKey, key: nil)
        XCTAssertFalse(NoVideoReader().isReady)
    }

    func testNetworkFailureIsReported() async {
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        do {
            _ = try await reader().transcript(of: page)
            XCTFail("Expected a network error")
        } catch {
            guard case GeminiError.network = error else { return XCTFail("\(error)") }
        }
    }

    func testConnectionCheckOnlyReadsTheModel() async throws {
        StubURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/v1beta/models/gemini-3.8-flash")
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-key")
            return (StubURLProtocol.response(url: request.url!), Data())
        }
        try await reader(.flash).checkConnection()

        stub(realInvalidKeyReply, status: 400)
        do {
            try await reader().checkConnection()
            XCTFail("Expected an invalid key error")
        } catch {
            XCTAssertEqual(error as? GeminiError, .invalidKey)
        }
    }
}

@MainActor
final class VideoSettingsTests: XCTestCase {
    private let claudeStore = MemoryKeyStore()
    private let videoStore = MemoryKeyStore()
    private let defaults = UserDefaults(suiteName: "VideoSettingsTests")!

    override func setUp() { defaults.removePersistentDomain(forName: "VideoSettingsTests") }

    private func makeSettings() -> AISettings {
        AISettings(keys: claudeStore, videoKeys: videoStore, defaults: defaults)
    }

    func testNoKeyMeansNoVideoReadingAndAnOldInstallKeyIsDropped() {
        videoStore.key = "old-install-gemini-key-0000"
        let settings = makeSettings()
        XCTAssertFalse(settings.hasVideoKey)
        XCTAssertNil(videoStore.key)
        XCTAssertFalse(settings.videoReader.isReady)
    }

    func testKeyAndModelSurviveRelaunchAndStaySeparateFromClaude() throws {
        let settings = makeSettings()
        try settings.saveVideoKey("  gemini-key-0123456789abcdef\n")
        settings.videoModel = .flash
        XCTAssertFalse(settings.hasAPIKey)
        XCTAssertNil(claudeStore.key)
        XCTAssertEqual(settings.engine, .onDevice)

        let relaunched = makeSettings()
        XCTAssertTrue(relaunched.hasVideoKey)
        XCTAssertEqual(relaunched.videoReader.model, .flash)
        XCTAssertEqual(relaunched.videoReader.apiKey, "gemini-key-0123456789abcdef")

        relaunched.deleteVideoKey()
        XCTAssertNil(videoStore.key)
        XCTAssertFalse(relaunched.videoReader.isReady)
    }

    func testKeyThatWasUnreadableAtLaunchIsFoundLater() {
        let settings = makeSettings()
        videoStore.key = "gemini-key-0123456789abcdef"
        XCTAssertFalse(settings.videoReader.isReady)
        settings.refresh()
        XCTAssertTrue(settings.hasVideoKey)
        XCTAssertTrue(settings.videoReader.isReady)
    }

    func testKeyFormat() {
        XCTAssertTrue(AISettings.isPlausibleVideoKey(" AIzaSyA-0123456789_abcdefghij \n"))
        for bad in ["", "short", "sk-ant-api03-0123456789abcdefghij", "0123456789 0123456789 0", "あいうえおかきくけこさしすせそたちつてとな"] {
            XCTAssertFalse(AISettings.isPlausibleVideoKey(bad), bad)
        }
    }
}
