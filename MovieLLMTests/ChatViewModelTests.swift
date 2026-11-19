import XCTest
@testable import MovieLLM

@MainActor
final class ChatViewModelTests: XCTestCase {
    private var llm: FakeLLM!
    private var viewModel: ChatViewModel!

    override func setUp() async throws {
        llm = FakeLLM()
        viewModel = ChatViewModel(llm: llm)
    }

    func testStreamedSnapshotsReplaceTheReplyText() async {
        llm.chatScripts = [[.snapshot("こ"), .snapshot("こん"), .snapshot("こんにちは")]]
        XCTAssertTrue(viewModel.send("やあ"))
        await waitUntil { !self.viewModel.isStreaming }

        XCTAssertEqual(viewModel.messages.map(\.role), [.user, .assistant])
        XCTAssertEqual(viewModel.messages.last?.text, "こんにちは")
        XCTAssertNil(viewModel.errorMessage)
    }

    func testEmptyOrWhitespaceInputIsIgnored() {
        XCTAssertFalse(viewModel.send("   \n"))
        XCTAssertTrue(viewModel.messages.isEmpty)
    }

    func testCannotSendWhileStreaming() async {
        llm.chatScripts = [[.snapshot("a"), .hang]]
        XCTAssertTrue(viewModel.send("1つめ"))
        XCTAssertFalse(viewModel.send("2つめ"))
        viewModel.stop()
        await waitUntil { !self.viewModel.isStreaming }
        XCTAssertEqual(viewModel.messages.filter { $0.role == .user }.count, 1)
    }

    func testStopKeepsPartialText() async {
        llm.chatScripts = [[.snapshot("途中まで"), .hang]]
        viewModel.send("質問")
        await waitUntil { self.viewModel.messages.last?.text == "途中まで" }
        viewModel.stop()
        await waitUntil { !self.viewModel.isStreaming }

        XCTAssertEqual(viewModel.messages.last?.text, "途中まで")
        XCTAssertNil(viewModel.errorMessage)
    }

    func testErrorShowsMessageAndRemovesEmptyReply() async {
        llm.chatScripts = [[.fail(LLMError.guardrail)]]
        viewModel.send("質問")
        await waitUntil { !self.viewModel.isStreaming }

        XCTAssertEqual(viewModel.messages.map(\.role), [.user])
        XCTAssertEqual(viewModel.errorMessage, LLMError.guardrail.errorDescription)
    }

    func testRetryResendsTheLastQuestionWithoutDuplicatingIt() async {
        llm.chatScripts = [[.fail(LLMError.busy)], [.snapshot("答え")]]
        viewModel.send("質問")
        await waitUntil { !self.viewModel.isStreaming }
        viewModel.retry()
        await waitUntil { !self.viewModel.isStreaming }

        XCTAssertEqual(viewModel.messages.map(\.text), ["質問", "答え"])
        XCTAssertNil(viewModel.errorMessage)
    }

    func testContextOverflowRetriesWithShorterHistory() async {
        llm.chatScripts = [[.snapshot("長い返答"), .snapshot("長い返答です")]]
        viewModel.send("1つめの質問")
        await waitUntil { !self.viewModel.isStreaming }

        // 2回目の送信は、1回目の試行で文脈があふれ、短い履歴でやり直して成功する。
        llm.chatScripts = [[.fail(LLMError.contextTooLong)], [.snapshot("やり直せた")]]
        viewModel.send("2つめの質問")
        await waitUntil { !self.viewModel.isStreaming }

        XCTAssertEqual(viewModel.messages.last?.text, "やり直せた")
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(llm.chatPrompts.count, 3) // 1回目 + 2回目の失敗 + やり直し
    }

    func testContextOverflowOnTheLastAttemptIsReported() async {
        llm.chatScripts = [[.fail(LLMError.contextTooLong)], [.fail(LLMError.contextTooLong)]]
        viewModel.send("質問")
        await waitUntil { !self.viewModel.isStreaming }

        XCTAssertEqual(viewModel.errorMessage, LLMError.contextTooLong.errorDescription)
        XCTAssertEqual(llm.chatPrompts.count, ChatViewModel.historyBudgets.count)
    }

    func testPreviousTurnsAreIncludedInThePrompt() async {
        llm.chatScripts = [[.snapshot("最初の返答")], [.snapshot("次の返答")]]
        viewModel.send("最初の質問")
        await waitUntil { !self.viewModel.isStreaming }
        viewModel.send("次の質問")
        await waitUntil { !self.viewModel.isStreaming }

        let secondPrompt = llm.chatPrompts[1]
        XCTAssertTrue(secondPrompt.contains("ユーザー: 最初の質問"))
        XCTAssertTrue(secondPrompt.contains("シネマ: 最初の返答"))
        XCTAssertTrue(secondPrompt.hasSuffix("次の質問"))
    }

    func testResetClearsEverything() async {
        llm.chatScripts = [[.snapshot("返答")]]
        viewModel.send("質問")
        await waitUntil { !self.viewModel.isStreaming }
        viewModel.reset()

        XCTAssertTrue(viewModel.messages.isEmpty)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertFalse(viewModel.isStreaming)
    }
}
