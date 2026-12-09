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

    func testRequiresSourceAndInstructionToStart() {
        let vm = makeViewModel()
        XCTAssertFalse(vm.canStart)
        vm.urlText = "これは URL ではない"
        XCTAssertFalse(vm.canStart)
        vm.urlText = videoURL
        XCTAssertTrue(vm.canStart)
        vm.instruction = "  "
        XCTAssertFalse(vm.canStart)
    }

    func testCanStartWithPastedText() {
        let vm = makeViewModel()
        vm.inputKind = .text
        vm.pastedText = "字幕です"
        XCTAssertTrue(vm.canStart)
    }

    func testExtractFromYouTubeURL() async {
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

    func testTextInputIgnoresEnteredURL() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["完了"] }
        let vm = makeViewModel(llm: llm, transcript: .failure(SourceError.noCaptions))
        vm.urlText = videoURL
        vm.pastedText = "貼り付けた字幕"
        vm.inputKind = .text

        vm.start()
        await waitUntil { vm.phase == .done }

        XCTAssertEqual(vm.phase, .done)
        XCTAssertTrue(llm.streamPrompts[0].contains("貼り付けた字幕"))
    }

    func testSourceFailureSwitchesToTextInput() async {
        let vm = makeViewModel(transcript: .failure(SourceError.noCaptions))
        vm.urlText = videoURL
        XCTAssertEqual(vm.inputKind, .url)

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(SourceError.noCaptions.errorDescription ?? ""))
        XCTAssertEqual(vm.inputKind, .text)
        XCTAssertTrue(vm.result.isEmpty)
    }

    func testUnavailableLLMReportsGuidance() async {
        let llm = FakeLLM()
        llm.availability = .unavailable(.appleIntelligenceNotEnabled)
        let vm = makeViewModel(llm: llm)
        vm.urlText = videoURL

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        guard case let .failed(message) = vm.phase else {
            return XCTFail("Expected failed phase")
        }
        XCTAssertTrue(message.contains("Apple Intelligence"))
    }

    func testLLMErrorSetsFailedPhase() async {
        let llm = FakeLLM()
        llm.streamError = LLMError.guardrail
        let vm = makeViewModel(llm: llm)
        vm.inputKind = .text
        vm.pastedText = "字幕"

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(LLMError.guardrail.errorDescription ?? ""))
    }

    func testCancelResetsToIdle() async {
        let llm = FakeLLM()
        llm.respondHandler = { _ in
            try await Task.sleep(nanoseconds: 60_000_000_000)
            return ""
        }
        let segments = (1...200).map { "長い字幕その\($0)行目の内容です。" }
        let vm = makeViewModel(llm: llm, transcript: .success(Transcript(segments: segments)))
        vm.urlText = videoURL

        vm.start()
        await waitUntil { if case .reading = vm.phase { return true } else { return false } }
        XCTAssertTrue(vm.isRunning)

        vm.cancel()
        await waitUntil { !vm.isRunning }
        XCTAssertEqual(vm.phase, .idle)
        XCTAssertTrue(vm.result.isEmpty)
    }

    func testSourceResolutionAcrossInputKinds() {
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
        XCTAssertEqual(vm.urlText, videoURL)

        vm.pastedText = "貼り付け"
        vm.inputKind = .text
        XCTAssertEqual(vm.source, .pasted("貼り付け"))
    }

    func testSwitchingInputKindPreservesStoredValues() {
        let vm = makeViewModel()
        vm.urlText = videoURL
        vm.pastedText = "貼り付け"

        XCTAssertEqual(vm.source, .youtube("dQw4w9WgXcQ"))
        vm.inputKind = .text
        XCTAssertEqual(vm.source, .pasted("貼り付け"))
        vm.inputKind = .url
        XCTAssertEqual(vm.source, .youtube("dQw4w9WgXcQ"))
    }

    func testRemoveFileSwitchesBackToURL() {
        let vm = makeViewModel()
        vm.attach(file: URL(fileURLWithPath: "/tmp/a.mp4"), displayName: "a.mp4")
        vm.removeFile()
        XCTAssertNil(vm.source)
        XCTAssertNil(vm.attachedFileName)
        XCTAssertEqual(vm.inputKind, .url)
    }

    func testRemoveIgnoresUnmanagedDirectory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("source.mp4")
        try Data().write(to: file)

        ImportedFiles.remove(file)

        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testRemoveDeletesManagedImportDirectory() throws {
        let original = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        try Data().write(to: original)
        defer { try? FileManager.default.removeItem(at: original) }
        let copy = try ImportedFiles.copy(from: original)

        ImportedFiles.remove(copy)

        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
    }

    func testExtractFromWebPageURL() async {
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

    func testExtractFromMediaFile() async {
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

    func testSpeechFailureSwitchesToTextInput() async {
        speech.result = .failure(SourceError.noAudio)
        let vm = makeViewModel()
        vm.attach(file: URL(fileURLWithPath: "/tmp/silent.mp4"), displayName: "silent.mp4")

        vm.start()
        await waitUntil { if case .failed = vm.phase { return true } else { return false } }

        XCTAssertEqual(vm.phase, .failed(SourceError.noAudio.errorDescription ?? ""))
        XCTAssertEqual(vm.inputKind, .text)
    }

    func testApplyPresetUpdatesInstruction() {
        let vm = makeViewModel()
        vm.apply(ExtractionPreset.all[1])
        XCTAssertEqual(vm.instruction, ExtractionPreset.all[1].instruction)
    }

    func testFollowUpReusesLoadedTranscript() async {
        let llm = FakeLLM()
        llm.streamHandler = { prompt in prompt.contains("質問:") ? ["玉ねぎです"] : ["材料の一覧"] }
        web.result = .success(Transcript(title: "レシピ", segments: ["玉ねぎを切る。分量は1個。"]))
        let vm = makeViewModel(llm: llm)
        vm.urlText = "https://example.com/recipe"

        vm.start()
        await waitUntil { vm.hasConversation }
        XCTAssertEqual(vm.messages.map(\.role), [.user, .assistant])

        vm.questionText = String(repeating: "あ", count: ExtractViewModel.maxQuestionLength + 1)
        XCTAssertTrue(vm.isQuestionTooLong)
        XCTAssertFalse(vm.canAsk)

        vm.questionText = "玉ねぎの分量は？"
        vm.ask()
        await waitUntil { vm.messages.count == 4 && !vm.isAnswering }

        XCTAssertEqual(vm.messages.map(\.role), [.user, .assistant, .user, .assistant])
        XCTAssertEqual(vm.messages.last?.text, "玉ねぎです")
        XCTAssertEqual(web.requested.count, 1)
        XCTAssertTrue(llm.streamPrompts.last?.contains("玉ねぎを切る。分量は1個。") == true)
        XCTAssertTrue(llm.streamPrompts.last?.contains("玉ねぎの分量は？") == true)
    }

    func testFollowUpPassesPreviousAnswerAsContext() async {
        let llm = FakeLLM()
        llm.streamHandler = { prompt in
            if prompt.contains("質問: 二つ目") { return ["二つ目の答え"] }
            if prompt.contains("質問: 一つ目") { return ["一つ目の答え"] }
            return ["初回の結果"]
        }
        let vm = makeViewModel(llm: llm)
        vm.inputKind = .text
        vm.pastedText = "元の文章"
        vm.start()
        await waitUntil { vm.hasConversation }

        vm.questionText = "一つ目"
        vm.ask()
        await waitUntil { vm.messages.count == 4 && !vm.isAnswering }
        vm.questionText = "二つ目"
        vm.ask()
        await waitUntil { vm.messages.count == 6 && !vm.isAnswering }

        XCTAssertTrue(llm.streamPrompts.last?.contains("一つ目の答え") == true)
        XCTAssertEqual(vm.messages.last?.text, "二つ目の答え")
    }

    func testFailedFollowUpRestoresQuestion() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["初回の結果"] }
        let vm = makeViewModel(llm: llm)
        vm.inputKind = .text
        vm.pastedText = "元の文章"
        vm.start()
        await waitUntil { vm.hasConversation }

        llm.streamError = LLMError.guardrail
        vm.questionText = "追加の質問"
        vm.ask()
        await waitUntil { vm.answerError != nil }

        XCTAssertEqual(vm.questionText, "追加の質問")
        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertFalse(vm.isAnswering)
    }

    func testCancelFollowUpRestoresQuestion() async {
        let llm = FakeLLM()
        llm.respondHandler = { _ in "関連メモ" }
        llm.streamHandler = { _ in ["初回の結果"] }
        let transcript = Transcript(segments: (1...200).map { "玉ねぎを切る手順\($0)。" })
        let vm = makeViewModel(llm: llm, transcript: .success(transcript))
        vm.urlText = videoURL
        vm.start()
        await waitUntil { vm.hasConversation }

        llm.respondHandler = { _ in
            try await Task.sleep(nanoseconds: 60_000_000_000)
            return "関連メモ"
        }
        vm.questionText = "切り方は？"
        vm.ask()
        await waitUntil { vm.answerProgress?.contains("確認中") == true }
        vm.cancelAnswer()

        XCTAssertEqual(vm.questionText, "切り方は？")
        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertFalse(vm.isAnswering)
    }

    func testNewConversationResetsAllState() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["初回の結果"] }
        let vm = makeViewModel(llm: llm)
        vm.inputKind = .text
        vm.pastedText = "元の文章"
        vm.start()
        await waitUntil { vm.hasConversation }

        vm.newConversation()

        XCTAssertFalse(vm.hasConversation)
        XCTAssertTrue(vm.messages.isEmpty)
        XCTAssertEqual(vm.result, "")
        XCTAssertEqual(vm.pastedText, "")
        XCTAssertNil(vm.source)
        XCTAssertEqual(vm.phase, .idle)
    }
}
