import XCTest
@testable import MovieLLM

final class SSEParserTests: XCTestCase {
    func testParsesTextDelta() {
        let line = #"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"こんにちは"}}"#
        XCTAssertEqual(SSEParser.parse(line: line), .text("こんにちは"))
    }

    func testParsesDataLineWithoutSpaceAfterColon() {
        let line = #"data:{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"A"}}"#
        XCTAssertEqual(SSEParser.parse(line: line), .text("A"))
    }

    func testParsesStopReason() {
        let line = #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn","stop_sequence":null},"usage":{"output_tokens":12}}"#
        XCTAssertEqual(SSEParser.parse(line: line), .stop("end_turn"))
    }

    func testParsesRefusalStopReason() {
        let line = #"data: {"type":"message_delta","delta":{"stop_reason":"refusal","stop_details":{"type":"refusal","category":"cyber"}},"usage":{"output_tokens":0}}"#
        XCTAssertEqual(SSEParser.parse(line: line), .stop("refusal"))
    }

    func testMessageDeltaWithNullStopReasonIsIgnored() {
        let line = #"data: {"type":"message_delta","delta":{"stop_reason":null},"usage":{"output_tokens":1}}"#
        XCTAssertNil(SSEParser.parse(line: line))
    }

    func testIgnoresThinkingDelta() {
        let line = #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"考え中"}}"#
        XCTAssertNil(SSEParser.parse(line: line))
    }

    func testIgnoresFallbackBlockStart() {
        let line = #"data: {"type":"content_block_start","index":0,"content_block":{"type":"fallback","from":{"model":"a"},"to":{"model":"b"}}}"#
        XCTAssertNil(SSEParser.parse(line: line))
    }

    func testParsesErrorEvent() {
        let line = #"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#
        XCTAssertEqual(SSEParser.parse(line: line), .failure("Overloaded"))
    }

    func testIgnoresNonDataLines() {
        XCTAssertNil(SSEParser.parse(line: "event: content_block_delta"))
        XCTAssertNil(SSEParser.parse(line: ": ping"))
        XCTAssertNil(SSEParser.parse(line: ""))
    }

    func testIgnoresMalformedJSON() {
        XCTAssertNil(SSEParser.parse(line: "data: {not json"))
        XCTAssertNil(SSEParser.parse(line: "data: [DONE]"))
    }
}
