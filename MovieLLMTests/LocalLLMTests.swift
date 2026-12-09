import XCTest
@testable import MovieLLM

final class LocalLLMTests: XCTestCase {
    func testUnavailableReasonsProvideDistinctTitlesAndGuidance() {
        let reasons: [LLMUnavailableReason] = [
            .deviceNotEligible, .appleIntelligenceNotEnabled, .modelNotReady, .unsupportedLanguage, .unknown,
        ]
        for reason in reasons {
            XCTAssertFalse(reason.title.isEmpty)
            XCTAssertFalse(reason.guidance.isEmpty)
        }
        XCTAssertEqual(Set(reasons.map(\.title)).count, reasons.count)
    }

    func testUnavailableErrorIncludesReasonAndGuidance() {
        let message = LLMError.unavailable(.appleIntelligenceNotEnabled).errorDescription ?? ""
        XCTAssertTrue(message.contains("Apple Intelligence がオフ"))
        XCTAssertTrue(message.contains("設定"))
    }

    func testErrorDescriptionsAreNonEmpty() {
        let errors: [LLMError] = [
            .contextTooLong, .guardrail, .unsupportedLanguage, .modelNotReady, .busy, .decoding, .other("x"),
        ]
        for error in errors {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty)
        }
    }

    func testPromptsAndPresetsAreValid() {
        XCTAssertFalse(Prompts.system.isEmpty)
        XCTAssertFalse(Prompts.followUpSystem.isEmpty)
        XCTAssertFalse(ExtractionPreset.all.isEmpty)
        for preset in ExtractionPreset.all {
            XCTAssertFalse(preset.title.isEmpty)
            XCTAssertFalse(preset.instruction.isEmpty)
        }
        XCTAssertEqual(Set(ExtractionPreset.all.map(\.title)).count, ExtractionPreset.all.count)
    }

    func testAppleIntelligenceAvailabilityQuery() {
        switch AppleIntelligenceLLM().availability {
        case .available, .unavailable:
            break
        }
    }

    @MainActor
    func testStatusRefreshUpdatesAvailability() {
        let llm = FakeLLM()
        llm.availability = .unavailable(.modelNotReady)
        let status = LLMStatus(llm: llm)
        XCTAssertFalse(status.isAvailable)

        llm.availability = .available
        status.refresh()
        XCTAssertTrue(status.isAvailable)
    }
}
