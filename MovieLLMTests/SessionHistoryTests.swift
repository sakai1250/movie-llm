import XCTest
@testable import MovieLLM

@MainActor
final class SessionHistoryTests: XCTestCase {
    private func makeViewModel(
        llm: FakeLLM = FakeLLM(),
        web: FakeWebFetcher? = nil,
        speech: FakeSpeech = FakeSpeech(),
        sessions: SessionStoring = InMemorySessionStore()
    ) -> ExtractViewModel {
        ExtractViewModel(
            llm: llm,
            web: web ?? Self.nikujagaPage(),
            speech: speech,
            sessions: sessions
        )
    }

    private static func nikujagaPage() -> FakeWebFetcher {
        let web = FakeWebFetcher()
        web.result = .success(Transcript(title: "肉じゃが", segments: ["じゃがいもを切る", "醤油は大さじ2"]))
        return web
    }

    func testFileSessionStorePersistsAndSortsByUpdatedAt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("session-tests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fileURL = folder.appendingPathComponent("sessions.json")

        let store = FileSessionStore(fileURL: fileURL)
        XCTAssertTrue(store.loadAll().isEmpty)

        let older = SavedSession(
            id: UUID(),
            title: "古いセッション",
            updatedAt: Date(timeIntervalSince1970: 1_000),
            transcript: Transcript(title: "古い", segments: ["一行目"]),
            messages: [
                .init(role: .user, text: "要点"),
                .init(role: .assistant, text: "古い結果"),
            ]
        )
        let newer = SavedSession(
            id: UUID(),
            title: "新しいセッション",
            updatedAt: Date(timeIntervalSince1970: 2_000),
            transcript: Transcript(title: "新しい", segments: ["二行目"]),
            messages: [
                .init(role: .user, text: "レシピ"),
                .init(role: .assistant, text: "新しい結果"),
            ]
        )

        store.save([older, newer])

        let reloaded = FileSessionStore(fileURL: fileURL).loadAll()
        XCTAssertEqual(reloaded, [newer, older])
    }

    func testExtractionAutomaticallySavesSessionAndPreservesOnNewConversation() async {
        let store = InMemorySessionStore()
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["【材料】\n・じゃがいも"] }
        let vm = makeViewModel(llm: llm, sessions: store)
        vm.urlText = "https://example.com/nikujaga"

        vm.start()
        await waitUntil { vm.hasConversation }

        XCTAssertEqual(vm.history.count, 1)
        XCTAssertEqual(vm.history.first?.title, "肉じゃが")
        XCTAssertEqual(vm.currentSessionID, vm.history.first?.id)
        XCTAssertEqual(store.loadAll().count, 1)

        vm.newConversation()
        XCTAssertFalse(vm.hasConversation)
        XCTAssertNil(vm.currentSessionID)
        XCTAssertEqual(vm.history.count, 1)
    }

    func testResumeAcrossRelaunchAllowsFollowUpAndUpdatesExistingSession() async {
        let store = InMemorySessionStore()
        let web = FakeWebFetcher()
        web.result = .success(Transcript(title: "カレーのレシピ", segments: ["玉ねぎは2個使う。", "弱火で20分煮込む。"]))

        let firstLLM = FakeLLM()
        firstLLM.streamHandler = { _ in ["初回まとめ"] }
        let firstVM = makeViewModel(llm: firstLLM, web: web, sessions: store)
        firstVM.urlText = "https://example.com/curry"
        firstVM.start()
        await waitUntil { firstVM.hasConversation }

        guard let saved = store.loadAll().first else {
            return XCTFail("Expected saved session")
        }
        XCTAssertEqual(web.requested.count, 1)

        // Simulate app relaunch with a fresh ViewModel reading from the same store
        let secondLLM = FakeLLM()
        secondLLM.streamHandler = { _ in ["20分です"] }
        let secondVM = makeViewModel(llm: secondLLM, web: web, sessions: store)
        XCTAssertEqual(secondVM.history.count, 1)
        XCTAssertFalse(secondVM.hasConversation)

        secondVM.resume(saved)
        XCTAssertTrue(secondVM.hasConversation)
        XCTAssertEqual(secondVM.currentSessionID, saved.id)
        XCTAssertEqual(secondVM.sourceTitle, "カレーのレシピ")
        XCTAssertEqual(secondVM.messages.count, 2)

        secondVM.questionText = "煮込む時間は？"
        secondVM.ask()
        await waitUntil { secondVM.messages.count == 4 && !secondVM.isAnswering }

        // No network re-fetch; existing session updated in-place rather than duplicated
        XCTAssertEqual(web.requested.count, 1)
        XCTAssertEqual(secondVM.history.count, 1)
        XCTAssertEqual(secondVM.history.first?.id, saved.id)
        XCTAssertEqual(secondVM.history.first?.messages.count, 4)
        XCTAssertEqual(secondVM.history.first?.messages.last?.text, "20分です")
        XCTAssertTrue(secondLLM.streamPrompts.last?.contains("弱火で20分煮込む。") == true)
    }

    func testDeletingActiveSessionResetsConversationWhileDeletingInactiveKeepsIt() async {
        let store = InMemorySessionStore()
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["結果"] }
        let vm = makeViewModel(llm: llm, sessions: store)

        vm.inputKind = .text
        vm.pastedText = "最初のメモ本文"
        vm.start()
        await waitUntil { vm.hasConversation }
        let firstID = try! XCTUnwrap(vm.currentSessionID)

        vm.newConversation()
        vm.inputKind = .text
        vm.pastedText = "二番目のメモ本文"
        vm.start()
        await waitUntil { vm.hasConversation }
        let secondID = try! XCTUnwrap(vm.currentSessionID)

        XCTAssertEqual(vm.history.count, 2)

        // Delete inactive first session -> active second session stays open
        vm.deleteSession(id: firstID)
        XCTAssertEqual(vm.history.map(\.id), [secondID])
        XCTAssertTrue(vm.hasConversation)
        XCTAssertEqual(vm.currentSessionID, secondID)

        // Delete active second session -> resets conversation view
        vm.deleteSession(id: secondID)
        XCTAssertTrue(vm.history.isEmpty)
        XCTAssertFalse(vm.hasConversation)
        XCTAssertNil(vm.currentSessionID)
    }

    func testClearHistoryRemovesAllAndResetsActiveSession() async {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["結果"] }
        let vm = makeViewModel(llm: llm)
        vm.inputKind = .text
        vm.pastedText = "本文"
        vm.start()
        await waitUntil { vm.hasConversation }

        vm.clearHistory()

        XCTAssertTrue(vm.history.isEmpty)
        XCTAssertFalse(vm.hasConversation)
        XCTAssertNil(vm.currentSessionID)
    }

    func testMakeTitleFallbackOrder() {
        XCTAssertEqual(
            SavedSession.makeTitle(
                transcript: Transcript(title: "動画タイトル", segments: ["本文"]),
                fileName: "a.mp4",
                urlText: "https://example.com"
            ),
            "動画タイトル"
        )
        XCTAssertEqual(
            SavedSession.makeTitle(
                transcript: Transcript(segments: ["本文"]),
                fileName: "lecture.m4a",
                urlText: ""
            ),
            "lecture.m4a"
        )
        XCTAssertEqual(
            SavedSession.makeTitle(
                transcript: Transcript(segments: ["貼り付けた先頭行のテキスト"]),
                fileName: nil,
                urlText: ""
            ),
            "貼り付けた先頭行のテキスト"
        )
    }
}
