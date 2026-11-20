import XCTest
@testable import MovieLLM

@MainActor
final class ExtractViewModelTests: XCTestCase {
    private let videoURL = "https://youtu.be/dQw4w9WgXcQ"

    private let web = FakeWebFetcher()
    private let speech = FakeSpeech()

    private func makeViewModel(
        llm: FakeLLM = FakeLLM(),
        transcript: Result<Transcript, Error> = .success(Transcript(title: "カレー", segments: ["玉ねぎを切る"]))
    ) -> ExtractViewModel {
        ExtractViewModel(llm: llm, youtube: FakeFetcher(result: transcript), web: web, speech: speech)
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
        XCTAssertEqual(vm.sourceTitle, "カレー")
        XCTAssertFalse(vm.isRunning)
    }

    func testPastedTranscriptWinsOverTheURLAndSkipsFetching() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["完了"] }
        let vm = makeViewModel(llm: llm, transcript: .failure(SourceError.noCaptions))
        vm.urlText = videoURL
        vm.pastedText = "貼り付けた字幕"

        vm.start()
        await waitUntil { vm.phase == .done }

        XCTAssertEqual(vm.phase, .done)
        XCTAssertTrue(llm.streamPrompts[0].contains("貼り付けた字幕"))
    }

    func testFetchFailureShowsMessageAndOpensThePasteField() async {
        let vm = makeViewModel(transcript: .failure(SourceError.noCaptions))
        vm.urlText = videoURL
        XCTAssertFalse(vm.showPasteField)

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(SourceError.noCaptions.errorDescription!))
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

    // MARK: - 入力元の振り分け

    func testSourceFollowsTheInput() {
        let vm = makeViewModel()
        XCTAssertNil(vm.source)

        vm.urlText = "https://example.com/recipe/1"
        XCTAssertEqual(vm.source, .web(URL(string: "https://example.com/recipe/1")!))

        vm.urlText = videoURL
        XCTAssertEqual(vm.source, .youtube("dQw4w9WgXcQ"))

        let file = URL(fileURLWithPath: "/tmp/does-not-matter.mp4")
        vm.attach(file: file, displayName: "料理.mp4")
        XCTAssertEqual(vm.source, .file(file))
        XCTAssertEqual(vm.attachedFileName, "料理.mp4")
        XCTAssertEqual(vm.urlText, "", "ファイルを選ぶと URL の入力は消える")

        vm.pastedText = "貼り付け"
        XCTAssertEqual(vm.source, .pasted("貼り付け"))
    }

    func testRemovingTheFileFallsBackToTheURL() {
        let vm = makeViewModel()
        vm.attach(file: URL(fileURLWithPath: "/tmp/a.mp4"), displayName: "a.mp4")
        vm.removeFile()
        XCTAssertNil(vm.source)
        XCTAssertNil(vm.attachedFileName)
    }

    func testWebPageURLIsFetchedAsAPage() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["完了"] }
        web.result = .success(Transcript(title: "ハンバーグの作り方", segments: ["ひき肉を捏ねる"]))
        let vm = makeViewModel(llm: llm)
        vm.urlText = "https://example.com/hamburg"

        vm.start()
        await waitUntil { vm.phase == .done }

        XCTAssertEqual(web.requested, [URL(string: "https://example.com/hamburg")!])
        XCTAssertEqual(vm.sourceTitle, "ハンバーグの作り方")
        XCTAssertTrue(llm.streamPrompts[0].contains("ひき肉を捏ねる"))
    }

    func testFileIsTranscribedBySpeechRecognition() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["完了"] }
        let vm = makeViewModel(llm: llm)
        let file = URL(fileURLWithPath: "/tmp/cooking.mp4")
        vm.attach(file: file, displayName: "cooking.mp4")

        vm.start()
        await waitUntil { vm.phase == .done }

        XCTAssertEqual(speech.requested, [file])
        XCTAssertTrue(llm.streamPrompts[0].contains("文字起こしの結果"))
        XCTAssertTrue(web.requested.isEmpty)
    }

    func testSpeechFailureShowsMessageAndOpensThePasteField() async {
        speech.result = .failure(SourceError.noAudio)
        let vm = makeViewModel()
        vm.attach(file: URL(fileURLWithPath: "/tmp/silent.mp4"), displayName: "silent.mp4")

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(SourceError.noAudio.errorDescription!))
        XCTAssertTrue(vm.showPasteField)
    }

    func testApplyingAPresetReplacesTheInstruction() {
        let vm = makeViewModel()
        vm.apply(ExtractionPreset.all[1])
        XCTAssertEqual(vm.instruction, ExtractionPreset.all[1].instruction)
    }
}
