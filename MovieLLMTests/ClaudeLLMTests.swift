import XCTest
@testable import MovieLLM

final class ClaudeLLMTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func claude(_ model: ClaudeModel = .opus, key: String? = "sk-ant-test") -> ClaudeLLM {
        ClaudeLLM(model: model, apiKey: key, session: StubURLProtocol.makeSession())
    }

    private func stub(_ body: String, status: Int = 200) {
        StubURLProtocol.handler = { (StubURLProtocol.response(url: $0.url!, status: status), Data(body.utf8)) }
    }

    private func reply(_ llm: ClaudeLLM) async throws -> String {
        try await llm.respond(system: "s", prompt: "p", maxTokens: 100)
    }

    private func assertFailure(_ expected: some Error & Equatable, _ llm: ClaudeLLM, line: UInt = #line) async {
        do {
            let text = try await reply(llm)
            XCTFail("Expected \(expected), got \(text)", line: line)
        } catch {
            XCTAssertEqual(String(describing: error), String(describing: expected), line: line)
        }
    }

    private func sse(_ deltas: [String], stop: String?) -> String {
        var lines = [#"data: {"type":"message_start","message":{"id":"m"}}"#, #"data: {"type":"ping"}"#,
                     #"data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"考え"}}"#]
        lines += deltas.map { #"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"\#($0)"}}"# }
        if let stop { lines.append(#"data: {"type":"message_delta","delta":{"stop_reason":"\#(stop)"}}"#) }
        return lines.map { "event: x\n\($0)\n\n" }.joined()
    }

    func testStreamsCumulativeTextAndKeepsUnusualLineSeparators() async throws {
        stub(sse(["玉ねぎ", "\u{2028}1個"], stop: "end_turn"))
        var snapshots: [String] = []
        for try await text in claude().stream(system: "s", prompt: "p", maxTokens: 100) { snapshots.append(text) }
        XCTAssertEqual(snapshots, ["玉ねぎ", "玉ねぎ\u{2028}1個"])
    }

    func testStopReasons() async throws {
        stub(sse(["途中"], stop: "max_tokens"))
        let truncated = try await reply(claude())
        XCTAssertEqual(truncated, "途中" + ClaudeLLM.truncationNote)
        stub(sse(["途中"], stop: "refusal"))
        await assertFailure(LLMError.guardrail, claude())
        stub(sse(["途中"], stop: nil))
        await assertFailure(ClaudeError.interrupted, claude())
    }

    func testHTTPAndStreamErrors() async {
        let spend = #"{"error":{"message":"x","details":{"error_code":"enforced_spend_limit_reached"}}}"#
        let cases: [(Int, String, ClaudeError)] = [
            (401, "{}", .invalidKey), (402, "{}", .billing), (403, "{}", .forbidden), (404, "{}", .modelNotFound),
            (413, "{}", .tooLarge), (429, "{}", .rateLimited), (429, spend, .spendLimit), (529, "", .overloaded),
            (400, #"{"error":{"message":"bad"}}"#, .rejected("bad")),
        ]
        for (status, body, expected) in cases {
            stub(body, status: status)
            await assertFailure(expected, claude())
        }
        stub("data: {\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\"}}\n")
        await assertFailure(ClaudeError.overloaded, claude())
    }

    func testMissingKeyNeverSendsARequest() async {
        StubURLProtocol.handler = { _ in XCTFail("sent"); throw URLError(.cancelled) }
        XCTAssertEqual(claude(key: nil).availability, .unavailable(.missingAPIKey))
        await assertFailure(LLMError.unavailable(.missingAPIKey), claude(key: nil))
    }

    func testRequestShape() throws {
        for model in ClaudeModel.allCases {
            let request = try claude(model).messageRequest(system: "s", prompt: "p", maxTokens: 100)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
            XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
            XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant-test")
            XCTAssertEqual(body["model"] as? String, model.rawValue)
            XCTAssertEqual(body["fallbacks"] as? String, model == .haiku ? nil : "default")
            XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta") != nil, model != .haiku)
            for unsupported in ["temperature", "top_p", "top_k", "thinking"] { XCTAssertNil(body[unsupported]) }
        }
    }

    func testConnectionCheckOnlyReadsTheModel() async throws {
        StubURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/v1/models/claude-haiku-5-5")
            return (StubURLProtocol.response(url: request.url!), Data())
        }
        try await claude(.haiku).checkConnection()
    }
}

@MainActor
final class AISettingsTests: XCTestCase {
    private let store = MemoryKeyStore()
    private let videoStore = MemoryKeyStore()
    private let defaults = UserDefaults(suiteName: "AISettingsTests")!

    override func setUp() { defaults.removePersistentDomain(forName: "AISettingsTests") }

    func testDefaultsToOnDeviceAndDropsKeyFromEarlierInstall() {
        store.key = "sk-ant-old"
        let settings = AISettings(keys: store, videoKeys: videoStore, defaults: defaults)
        XCTAssertEqual(settings.engine, .onDevice)
        XCTAssertFalse(settings.hasAPIKey)
        XCTAssertTrue(settings.currentLLM is AppleIntelligenceLLM)
    }

    func testChoicesAndKeySurviveRelaunch() throws {
        let settings = AISettings(keys: store, videoKeys: videoStore, defaults: defaults)
        let status = LLMStatus(llm: settings.currentLLM)
        settings.onChange = { status.refresh() }
        settings.engine = .claude
        XCTAssertEqual(status.availability, .unavailable(.missingAPIKey))
        try settings.saveKey("  sk-ant-new\n")
        XCTAssertTrue(status.isAvailable)
        settings.model = .haiku

        let relaunched = AISettings(keys: store, videoKeys: videoStore, defaults: defaults)
        XCTAssertEqual(relaunched.engine, .claude)
        XCTAssertEqual(relaunched.claude.model, .haiku)
        XCTAssertEqual(relaunched.claude.apiKey, "sk-ant-new")

        settings.deleteKey()
        XCTAssertNil(store.key)
        XCTAssertFalse(status.isAvailable)
    }

    func testKeyThatWasUnreadableAtLaunchIsFoundLater() {
        let settings = AISettings(keys: store, videoKeys: videoStore, defaults: defaults)
        XCTAssertFalse(settings.hasAPIKey)
        store.key = "sk-ant-locked"
        settings.refresh()
        XCTAssertTrue(settings.hasAPIKey)
    }

    func testKeychainRoundTrip() throws {
        let keychain = KeychainAPIKeyStore(service: "MovieLLMTests")
        defer { keychain.delete() }
        do {
            try keychain.write("first")
        } catch let error as KeychainError where error.status == errSecMissingEntitlement {
            throw XCTSkip("The Keychain needs a signed build")
        }
        try keychain.write("second")
        XCTAssertEqual(keychain.read(), "second")
        keychain.delete()
        XCTAssertNil(keychain.read())
    }

    func testKeyFormat() {
        XCTAssertTrue(AISettings.isPlausibleKey(" sk-ant-api03-abc_DEF \n"))
        for bad in ["", "abc", "sk-ant-a b", "sk-ant-あ"] { XCTAssertFalse(AISettings.isPlausibleKey(bad), bad) }
    }
}
