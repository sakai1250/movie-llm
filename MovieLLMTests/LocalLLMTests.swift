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

    func testPromptsAndPresetsAreNotEmpty() {
        XCTAssertFalse(Prompts.system.isEmpty)
        XCTAssertFalse(ExtractionPreset.all.isEmpty)
        for preset in ExtractionPreset.all {
            XCTAssertFalse(preset.title.isEmpty)
            XCTAssertFalse(preset.instruction.isEmpty)
        }
        XCTAssertEqual(Set(ExtractionPreset.all.map(\.title)).count, ExtractionPreset.all.count)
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
