import XCTest
@testable import MovieLLM

final class PromptBuilderTests: XCTestCase {
    func testEmptyHistoryGivesEmptyPrompt() {
        XCTAssertEqual(PromptBuilder.chatPrompt(history: [], maxCharacters: 1000), "")
    }

    func testSingleQuestionIsPassedAsIs() {
        let history = [ChatTurn(role: .user, text: "おすすめは？")]
        XCTAssertEqual(PromptBuilder.chatPrompt(history: history, maxCharacters: 1000), "おすすめは？")
    }

    func testIncludesEarlierTurnsInOrder() {
        let history = [
            ChatTurn(role: .user, text: "A"),
            ChatTurn(role: .assistant, text: "B"),
            ChatTurn(role: .user, text: "C"),
        ]
        XCTAssertEqual(
            PromptBuilder.chatPrompt(history: history, maxCharacters: 1000),
            "これまでの会話:\nユーザー: A\nシネマ: B\n\nユーザーの最新の質問:\nC"
        )
    }

    func testDropsOldestTurnsFirstWhenOverBudget() {
        let history = [
            ChatTurn(role: .user, text: String(repeating: "A", count: 10)),
            ChatTurn(role: .assistant, text: String(repeating: "B", count: 10)),
            ChatTurn(role: .user, text: "C"),
        ]
        // 最新の質問 "C"(1) + 「シネマ: 」(5)+10 = 16 までは入り、さらに古い「ユーザー: 」(6)+10 は入らない。
        let prompt = PromptBuilder.chatPrompt(history: history, maxCharacters: 17)
        XCTAssertEqual(
            prompt,
            "これまでの会話:\nシネマ: BBBBBBBBBB\n\nユーザーの最新の質問:\nC"
        )
    }

    func testFallsBackToLatestQuestionOnlyWhenNoRoomForHistory() {
        let history = [
            ChatTurn(role: .assistant, text: String(repeating: "B", count: 50)),
            ChatTurn(role: .user, text: "C"),
        ]
        XCTAssertEqual(PromptBuilder.chatPrompt(history: history, maxCharacters: 10), "C")
    }

    func testClipsLongEarlierTurns() {
        let history = [
            ChatTurn(role: .assistant, text: String(repeating: "B", count: 500)),
            ChatTurn(role: .user, text: "C"),
        ]
        let prompt = PromptBuilder.chatPrompt(history: history, maxCharacters: 2000, perTurnLimit: 400)
        XCTAssertTrue(prompt.contains(String(repeating: "B", count: 400) + "…"))
        XCTAssertFalse(prompt.contains(String(repeating: "B", count: 401)))
    }

    func testClipsAnExcessivelyLongLatestQuestion() {
        let history = [ChatTurn(role: .user, text: String(repeating: "あ", count: 3000))]
        let prompt = PromptBuilder.chatPrompt(history: history, maxCharacters: 1800)
        XCTAssertEqual(prompt.count, 1801)
        XCTAssertTrue(prompt.hasSuffix("…"))
    }
}
