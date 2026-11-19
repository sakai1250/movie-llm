import Foundation

@MainActor
final class ChatViewModel: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isStreaming = false
    @Published private(set) var errorMessage: String?

    private let client: ClaudeServicing
    private let settings: SettingsStore
    private var streamTask: Task<Void, Never>?

    init(client: ClaudeServicing, settings: SettingsStore) {
        self.client = client
        self.settings = settings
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

        let request = ClaudeRequest(
            model: settings.model,
            system: Prompts.chatSystem,
            turns: ChatTurn.build(from: messages.dropLast()),
            maxTokens: 8000,
            effort: .low
        )
        let events = client.stream(request)
        streamTask = Task { [weak self] in
            await self?.consume(events, replyID: reply.id)
        }
        return true
    }

    func stop() {
        streamTask?.cancel()
    }

    /// 直前の質問をもう一度送る（通信エラーのあとなど）。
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

    private func consume(_ events: AsyncThrowingStream<ClaudeStreamEvent, Error>, replyID: UUID) async {
        defer {
            isStreaming = false
            streamTask = nil
            removeReplyIfEmpty(replyID)
        }
        do {
            for try await event in events {
                switch event {
                case let .text(chunk):
                    update(replyID) { $0.text += chunk }
                case let .stop(reason):
                    if let notice = Self.notice(forStopReason: reason) {
                        update(replyID) { $0.notice = notice }
                    }
                case let .failure(message):
                    errorMessage = ClaudeError.stream(message).localizedDescription
                }
            }
        } catch {
            if !Task.isCancelled {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        change(&messages[index])
    }

    private func removeReplyIfEmpty(_ id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }),
              messages[index].text.trimmed.isEmpty,
              messages[index].notice == nil
        else { return }
        messages.remove(at: index)
    }

    static func notice(forStopReason reason: String) -> String? {
        switch reason {
        case "refusal":
            return "安全上の理由で、この質問には回答できませんでした。言い方を変えてお試しください。"
        case "max_tokens":
            return "回答が長くなったため、途中で終了しました。「続けて」と送ると続きを聞けます。"
        default:
            return nil
        }
    }
}
