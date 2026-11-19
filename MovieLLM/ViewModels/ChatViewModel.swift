import Foundation

@MainActor
final class ChatViewModel: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isStreaming = false
    @Published private(set) var errorMessage: String?

    /// プロンプトに入れる会話の文字数の上限。端末内モデルの文脈からあふれたら、次の（短い）値でやり直す。
    static let historyBudgets = [1800, 600]

    private let llm: LocalLLM
    private var streamTask: Task<Void, Never>?

    init(llm: LocalLLM) {
        self.llm = llm
    }

    /// 質問を送って、返答のストリーミングを始める。送れなかったら false。
    @discardableResult
    func send(_ rawText: String) -> Bool {
        let text = rawText.trimmed
        guard !text.isEmpty, !isStreaming else { return false }

        errorMessage = nil
        messages.append(ChatMessage(role: .user, text: text))
        let reply = ChatMessage(role: .assistant, text: "")
        messages.append(reply)
        isStreaming = true

        let history = ChatTurn.build(from: messages.dropLast())
        streamTask = Task { [weak self] in
            await self?.consume(history: history, replyID: reply.id)
        }
        return true
    }

    func stop() {
        streamTask?.cancel()
    }

    /// 直前の質問をもう一度送る（エラーのあとなど）。
    func retry() {
        guard !isStreaming, let index = messages.lastIndex(where: { $0.role == .user }) else { return }
        let text = messages[index].text
        messages.removeSubrange(index...)
        send(text)
    }

    func reset() {
        streamTask?.cancel()
        streamTask = nil
        messages = []
        errorMessage = nil
        isStreaming = false
    }

    // MARK: - ストリームの受け取り

    private func consume(history: [ChatTurn], replyID: UUID) async {
        defer {
            isStreaming = false
            streamTask = nil
            removeReplyIfEmpty(replyID)
        }

        for (index, budget) in Self.historyBudgets.enumerated() {
            let prompt = PromptBuilder.chatPrompt(history: history, maxCharacters: budget)
            let isLastChance = index == Self.historyBudgets.count - 1
            do {
                for try await snapshot in llm.streamChat(system: Prompts.chatSystem, prompt: prompt) {
                    update(replyID) { $0.text = snapshot }
                }
                return
            } catch LLMError.contextTooLong where !isLastChance {
                // 履歴を減らして、最初からやり直す。
                update(replyID) { $0.text = "" }
            } catch {
                if !Task.isCancelled {
                    errorMessage = error.localizedDescription
                }
                return
            }
        }
    }

    private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        change(&messages[index])
    }

    private func removeReplyIfEmpty(_ id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }),
              messages[index].text.trimmed.isEmpty
        else { return }
        messages.remove(at: index)
    }
}
