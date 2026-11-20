import XCTest
@testable import MovieLLM

@MainActor
final class ExtractViewModelTests: XCTestCase {
    private let videoURL = "https://youtu.be/dQw4w9WgXcQ"

    private func makeViewModel(
        llm: FakeLLM = FakeLLM(),
        transcript: Result<Transcript, Error> = .success(Transcript(title: "カレー", segments: ["玉ねぎを切る"]))
    ) -> ExtractViewModel {
        ExtractViewModel(llm: llm, fetcher: FakeFetcher(result: transcript))
    }

    func testCannotStartWithoutSourceOrInstruction() {
        let vm = makeViewModel()
        XCTAssertFalse(vm.canStart)
        vm.urlText = "これは URL ではない"
        XCTAssertFalse(vm.canStart)
        vm.urlText = videoURL
        XCTAssertTrue(vm.canStart)
        vm.instruction = "  "
        XCTAssertFalse(vm.canStart)
    }

    func testPastedTranscriptAloneIsEnough() {
        let vm = makeViewModel()
        vm.pastedText = "字幕です"
        XCTAssertTrue(vm.canStart)
    }

    func testExtractsFromURL() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["【材料】\n・玉ねぎ"] }
        let vm = makeViewModel(llm: llm)
        vm.urlText = videoURL

        vm.start()
        await waitUntil { vm.phase == .done }

        XCTAssertEqual(vm.phase, .done)
        XCTAssertEqual(vm.result, "【材料】\n・玉ねぎ")
        XCTAssertEqual(vm.videoTitle, "カレー")
        XCTAssertFalse(vm.isRunning)
    }

    func testPastedTranscriptWinsOverTheURLAndSkipsFetching() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["完了"] }
        let vm = makeViewModel(llm: llm, transcript: .failure(TranscriptError.noCaptions))
        vm.urlText = videoURL
        vm.pastedText = "貼り付けた字幕"

        vm.start()
        await waitUntil { vm.phase == .done }

        XCTAssertEqual(vm.phase, .done)
        XCTAssertTrue(llm.streamPrompts[0].contains("貼り付けた字幕"))
    }

    func testFetchFailureShowsMessageAndOpensThePasteField() async {
        let vm = makeViewModel(transcript: .failure(TranscriptError.noCaptions))
        vm.urlText = videoURL
        XCTAssertFalse(vm.showPasteField)

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(TranscriptError.noCaptions.errorDescription!))
        XCTAssertTrue(vm.showPasteField)
        XCTAssertTrue(vm.result.isEmpty)
    }

    func testUnavailableModelFailsWithGuidance() async {
        let llm = FakeLLM()
        llm.availability = .unavailable(.appleIntelligenceNotEnabled)
        let vm = makeViewModel(llm: llm)
        vm.urlText = videoURL

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        guard case let .failed(message) = vm.phase else { return XCTFail("失敗になるはずでした") }
        XCTAssertTrue(message.contains("Apple Intelligence"))
    }

    func testLLMErrorShowsItsMessage() async {
        let llm = FakeLLM()
        llm.streamError = LLMError.guardrail
        let vm = makeViewModel(llm: llm)
        vm.pastedText = "字幕"

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(LLMError.guardrail.errorDescription!))
    }

    func testCancelReturnsToIdle() async {
        let llm = FakeLLM()
        llm.respondHandler = { _ in try await Task.sleep(nanoseconds: 60_000_000_000); return "" }
        let vm = makeViewModel(llm: llm, transcript: .success(Transcript(segments: (1...200).map { "長い字幕その\($0)行目の内容です。" })))
        vm.urlText = videoURL

        vm.start()
        await waitUntil { if case .reading = vm.phase { return true } else { return false } }
        XCTAssertTrue(vm.isRunning)

        vm.cancel()
        await waitUntil { !vm.isRunning }
        XCTAssertEqual(vm.phase, .idle)
        XCTAssertTrue(vm.result.isEmpty)
    }

    func testApplyingAPresetReplacesTheInstruction() {
        let vm = makeViewModel()
        vm.apply(ExtractionPreset.all[1])
        XCTAssertEqual(vm.instruction, ExtractionPreset.all[1].instruction)
    }
}
