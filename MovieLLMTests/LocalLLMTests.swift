import XCTest
@testable import MovieLLM

final class LocalLLMTests: XCTestCase {
    func testEveryUnavailableReasonHasGuidance() {
        let reasons: [LLMUnavailableReason] = [
            .deviceNotEligible, .appleIntelligenceNotEnabled, .modelNotReady, .unsupportedLanguage, .unknown,
        ]
        for reason in reasons {
            XCTAssertFalse(reason.title.isEmpty)
            XCTAssertFalse(reason.guidance.isEmpty)
        }
        XCTAssertEqual(Set(reasons.map(\.title)).count, reasons.count)
    }

    func testUnavailableErrorMentionsReasonAndGuidance() {
        let message = LLMError.unavailable(.appleIntelligenceNotEnabled).errorDescription ?? ""
        XCTAssertTrue(message.contains("Apple Intelligence がオフ"))
        XCTAssertTrue(message.contains("設定"))
    }

    func testEveryErrorHasAMessage() {
        let errors: [LLMError] = [
            .contextTooLong, .guardrail, .unsupportedLanguage, .modelNotReady, .busy, .decoding, .other("x"),
        ]
        for error in errors {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty)
        }
    }

    func testChatStartersAreNotEmpty() {
        XCTAssertFalse(Prompts.chatStarters.isEmpty)
        XCTAssertFalse(Prompts.chatSystem.isEmpty)
        XCTAssertFalse(Prompts.discoverSystem.isEmpty)
    }

    func testAppleIntelligenceAvailabilityDoesNotCrash() {
        // 実機では利用可否が端末しだい。ここでは呼び出せて、値が返ることだけを確かめる。
        switch AppleIntelligenceLLM().availability {
        case .available, .unavailable:
            break
        }
    }

    @MainActor
    func testStatusRefreshFollowsTheModel() {
        let llm = FakeLLM()
        llm.availability = .unavailable(.modelNotReady)
        let status = LLMStatus(llm: llm)
        XCTAssertFalse(status.isAvailable)

        llm.availability = .available
        status.refresh()
        XCTAssertTrue(status.isAvailable)
    }
}
