import XCTest
@testable import MovieLLM

final class ChatTurnTests: XCTestCase {
    func testKeepsAlternatingConversation() {
        let messages = [
            ChatMessage(role: .user, text: "おすすめは？"),
            ChatMessage(role: .assistant, text: "『A』です"),
            ChatMessage(role: .user, text: "他には？"),
        ]
        XCTAssertEqual(ChatTurn.build(from: messages), [
            ChatTurn(role: .user, text: "おすすめは？"),
            ChatTurn(role: .assistant, text: "『A』です"),
            ChatTurn(role: .user, text: "他には？"),
        ])
    }

    func testDropsEmptyMessages() {
        let messages = [
            ChatMessage(role: .user, text: "こんにちは"),
            ChatMessage(role: .assistant, text: "  \n"),
        ]
        XCTAssertEqual(ChatTurn.build(from: messages), [ChatTurn(role: .user, text: "こんにちは")])
    }

    func testMergesConsecutiveMessagesFromSameRole() {
        // 通信エラーのあとに続けて質問すると user が連続する。
        let messages = [
            ChatMessage(role: .user, text: "1つめ"),
            ChatMessage(role: .user, text: "2つめ"),
        ]
        XCTAssertEqual(ChatTurn.build(from: messages), [ChatTurn(role: .user, text: "1つめ\n\n2つめ")])
    }

    func testStartsWithUser() {
        let messages = [
            ChatMessage(role: .assistant, text: "先頭の assistant"),
            ChatMessage(role: .user, text: "質問"),
        ]
        XCTAssertEqual(ChatTurn.build(from: messages), [ChatTurn(role: .user, text: "質問")])
    }
}
