import SwiftUI

struct ChatView: View {
    @ObservedObject var viewModel: ChatViewModel
    @EnvironmentObject private var status: LLMStatus
    @EnvironmentObject private var router: AppRouter

    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    private let bottomID = "chat-bottom"

    var body: some View {
        Group {
            if case let .unavailable(reason) = status.availability {
                LLMUnavailableView(reason: reason)
            } else {
                conversation
            }
        }
        .navigationTitle("シネマ相談")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    viewModel.reset()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .disabled(viewModel.messages.isEmpty && !viewModel.isStreaming)
                .accessibilityLabel("新しい会話")
            }
        }
        .onAppear(perform: consumePendingPrompt)
        .onChange(of: router.pendingPrompt) { _, _ in consumePendingPrompt() }
        .onChange(of: status.isAvailable) { _, _ in consumePendingPrompt() }
    }

    // MARK: - 会話

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if viewModel.messages.isEmpty {
                            starterSuggestions
                        }
                        ForEach(viewModel.messages) { message in
                            MessageBubble(
                                message: message,
                                isStreaming: viewModel.isStreaming && message.id == viewModel.messages.last?.id
                            )
                            .id(message.id)
                        }
                        if let error = viewModel.errorMessage {
                            ErrorBanner(message: error, retryTitle: "もう一度送る") {
                                viewModel.retry()
                            }
                        }
                        Color.clear.frame(height: 1).id(bottomID)
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: viewModel.messages.last?.text) { _, _ in
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
                .onChange(of: viewModel.messages.count) { _, _ in
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
                .onChange(of: viewModel.errorMessage) { _, _ in
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
            }
            Divider()
            inputBar
        }
    }

    private var starterSuggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("映画のことなら何でも聞いてください")
                .font(.headline)
            Text("気分に合う作品探し、似た映画、ネタバレなしの見どころ紹介などをお手伝いします。会話はこの端末の中だけで処理されます。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(Prompts.chatStarters, id: \.self) { starter in
                Button {
                    viewModel.send(starter)
                } label: {
                    Text(starter)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("映画について聞いてみる", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
            Button {
                if viewModel.isStreaming {
                    viewModel.stop()
                } else {
                    submit()
                }
            } label: {
                Image(systemName: viewModel.isStreaming ? "stop.circle.fill" : "arrow.up.circle.fill")
                    .font(.system(size: 34))
            }
            .disabled(!viewModel.isStreaming && draft.trimmed.isEmpty)
            .accessibilityLabel(viewModel.isStreaming ? "停止" : "送信")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    // MARK: - 操作

    private func submit() {
        if viewModel.send(draft) {
            draft = ""
        }
    }

    private func consumePendingPrompt() {
        guard status.isAvailable, let prompt = router.pendingPrompt else { return }
        if viewModel.send(prompt) {
            router.pendingPrompt = nil
        }
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    let isStreaming: Bool

    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                if message.text.isEmpty && isStreaming {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("考え中…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else if !message.text.isEmpty {
                    Text(Markdown.attributed(message.text))
                        .textSelection(.enabled)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(isUser ? Color.white : Color.primary)
            .background(
                isUser ? Color.accentColor : Color(.secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            if !isUser { Spacer(minLength: 40) }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }
}

struct ErrorBanner: View {
    let message: String
    var retryTitle: String?
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.red)
            if let retryTitle, let retry {
                Button(retryTitle, action: retry)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 端末内 AI が使えないときに、理由と対処を案内する。
struct LLMUnavailableView: View {
    let reason: LLMUnavailableReason

    var body: some View {
        ContentUnavailableView {
            Label(reason.title, systemImage: "sparkles")
        } description: {
            Text(reason.guidance)
        }
    }
}
