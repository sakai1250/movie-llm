import XCTest
@testable import MovieLLM

final class ClaudeRequestTests: XCTestCase {
    private func makeRequest(
        model: ClaudeModel,
        schema: [String: Any]? = nil
    ) -> ClaudeRequest {
        ClaudeRequest(
            model: model,
            system: "システム",
            turns: [ChatTurn(role: .user, text: "こんにちは")],
            maxTokens: 1234,
            effort: .low,
            jsonSchema: schema
        )
    }

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let data = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testHeaders() throws {
        let request = try ClaudeAPI.makeURLRequest(makeRequest(model: .opus), apiKey: "sk-ant-test")
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertEqual(request.value(forHTTPHeaderField: "content-type"), "application/json")
    }

    func testBodyContainsBasicFields() throws {
        let request = try ClaudeAPI.makeURLRequest(makeRequest(model: .sonnet), apiKey: "k")
        let body = try jsonBody(request)
        XCTAssertEqual(body["model"] as? String, "claude-sonnet-5-5")
        XCTAssertEqual(body["max_tokens"] as? Int, 1234)
        XCTAssertEqual(body["stream"] as? Bool, true)
        XCTAssertEqual(body["system"] as? String, "システム")

        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages, [["role": "user", "content": "こんにちは"]])

        let outputConfig = try XCTUnwrap(body["output_config"] as? [String: Any])
        XCTAssertEqual(outputConfig["effort"] as? String, "low")
        XCTAssertNil(outputConfig["format"])
    }

    func testBodyDoesNotSendSamplingParameters() throws {
        // 2026-10-21 版では temperature / top_p / top_k を送ると 400 になる。
        let body = try jsonBody(ClaudeAPI.makeURLRequest(makeRequest(model: .opus), apiKey: "k"))
        XCTAssertNil(body["temperature"])
        XCTAssertNil(body["top_p"])
        XCTAssertNil(body["top_k"])
        XCTAssertNil(body["thinking"])
    }

    func testOpusAndSonnetOptIntoServerSideFallback() throws {
        for model in [ClaudeModel.opus, .sonnet] {
            let request = try ClaudeAPI.makeURLRequest(makeRequest(model: model), apiKey: "k")
            XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")
            XCTAssertEqual(try jsonBody(request)["fallbacks"] as? String, "default")
        }
    }

    func testHaikuDoesNotSendFallbacks() throws {
        let request = try ClaudeAPI.makeURLRequest(makeRequest(model: .haiku), apiKey: "k")
        XCTAssertNil(request.value(forHTTPHeaderField: "anthropic-beta"))
        XCTAssertNil(try jsonBody(request)["fallbacks"])
    }

    func testStructuredOutputSchemaIsSentInOutputConfig() throws {
        let request = try ClaudeAPI.makeURLRequest(
            makeRequest(model: .opus, schema: Prompts.recommendationSchema),
            apiKey: "k"
        )
        let outputConfig = try XCTUnwrap(try jsonBody(request)["output_config"] as? [String: Any])
        let format = try XCTUnwrap(outputConfig["format"] as? [String: Any])
        XCTAssertEqual(format["type"] as? String, "json_schema")
        XCTAssertNotNil(format["schema"] as? [String: Any])
    }
}
