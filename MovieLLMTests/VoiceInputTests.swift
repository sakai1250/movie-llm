import XCTest
@testable import MovieLLM

private final class FakeTranscriber: LiveTranscribing, @unchecked Sendable {
    let stream: AsyncThrowingStream<String, Error>
    let continuation: AsyncThrowingStream<String, Error>.Continuation
    var startError: Error?
    var lastWords: String?
    var cancelDelay: Duration = .zero
    var onStart: (() -> Void)?
    private(set) var isCancelled = false

    init() { (stream, continuation) = AsyncThrowingStream.makeStream() }

    func start() async throws -> AsyncThrowingStream<String, Error> {
        onStart?()
        if let startError { throw startError }
        return stream
    }

    func finish() async {
        if let lastWords { continuation.yield(lastWords) }
        continuation.finish()
    }

    func cancel() async {
        try? await Task.sleep(for: cancelDelay)
        isCancelled = true
        continuation.finish()
    }
}

@MainActor
final class VoiceInputTests: XCTestCase {
    private let fake = FakeTranscriber()
    private let llm = FakeLLM()
    private lazy var vm = ExtractViewModel(
        llm: self.llm, web: FakeWebFetcher(), speech: FakeSpeech(), voice: VoiceInputController { self.fake }
    )

    private func listen(_ field: VoiceInputController.Field) async {
        vm.toggleVoice(for: field)
        await waitUntil { self.vm.voice.phase == .listening }
    }

    func testDictationReplacesPresetAndEndsWithFinalWords() async {
        fake.lastWords = "材料だけ教えて。"
        await listen(.instruction)
        fake.continuation.yield("材料だけ")
        await waitUntil { self.vm.instruction == "材料だけ" }
        XCTAssertEqual(vm.instruction, "材料だけ")

        vm.toggleVoice(for: .instruction)
        await waitUntil { self.vm.voice.phase == .idle }
        XCTAssertEqual(vm.instruction, "材料だけ教えて。")
        XCTAssertNil(vm.voice.activeField)
    }

    func testDictationContinuesTypedText() async {
        vm.pastedText = "書いた文"
        await listen(.sourceText)
        fake.continuation.yield("話した文")
        await waitUntil { self.vm.pastedText != "書いた文" }
        XCTAssertEqual(vm.pastedText, "書いた文\n話した文")
    }

    func testStartingExtractionStopsListeningAndIgnoresLateWords() async {
        llm.streamHandler = { _ in ["完了"] }
        vm.inputKind = .text
        vm.pastedText = "元"
        await listen(.instruction)
        fake.continuation.yield("手順だけ")
        await waitUntil { self.vm.instruction == "手順だけ" }

        vm.start()
        fake.continuation.yield("遅れた言葉")
        await waitUntil { self.vm.phase == .done && self.fake.isCancelled }
        XCTAssertEqual(vm.instruction, "手順だけ")
        XCTAssertEqual(vm.voice.phase, .idle)
        XCTAssertTrue(fake.isCancelled)
    }

    func testTypingWhileTalkingIsNotOverwritten() async {
        await listen(.sourceText)
        fake.continuation.yield("話した文")
        await waitUntil { self.vm.pastedText == "話した文" }
        vm.pastedText = "手で直した文"
        fake.continuation.yield("話した文の続き")
        await waitUntil { self.vm.voice.phase == .idle }
        XCTAssertEqual(vm.pastedText, "手で直した文")
        XCTAssertEqual(vm.voice.phase, .idle)
    }

    func testMicrophoneIsReleasedWhenRecognitionEndsByItself() async {
        await listen(.question)
        fake.continuation.finish()
        await waitUntil { self.vm.voice.phase == .idle }
        XCTAssertEqual(vm.voice.phase, .idle)
        XCTAssertTrue(fake.isCancelled)
    }

    func testNextDictationWaitsUntilTheMicrophoneIsReleased() async {
        let first = FakeTranscriber()
        let second = FakeTranscriber()
        first.cancelDelay = .milliseconds(100)
        second.onStart = { XCTAssertTrue(first.isCancelled) }
        var queue = [first, second]
        let voice = VoiceInputController { queue.removeFirst() }
        voice.begin(.instruction) { _ in }
        await waitUntil { voice.phase == .listening }
        voice.begin(.question) { _ in }
        await waitUntil { voice.phase == .listening }
        XCTAssertEqual(voice.phase, .listening)
        XCTAssertEqual(voice.activeField, .question)
    }

    func testDeniedMicrophoneShowsGuidanceAndKeepsText() async {
        fake.startError = VoiceInputError.microphoneDenied
        let before = vm.instruction
        vm.toggleVoice(for: .instruction)
        await waitUntil { self.vm.voice.failure != nil }
        XCTAssertEqual(vm.voice.failure?.field, .instruction)
        XCTAssertTrue(vm.voice.failure?.message.contains("設定") == true)
        XCTAssertEqual(vm.instruction, before)
        XCTAssertEqual(vm.voice.phase, .idle)
    }
}
