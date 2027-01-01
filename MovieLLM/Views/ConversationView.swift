import SwiftUI

struct ConversationView: View {
    private static let bottomAnchorID = "thread-bottom"

    @ObservedObject var viewModel: ExtractViewModel
    @EnvironmentObject private var status: LLMStatus
    @EnvironmentObject private var ai: AISettings
    @FocusState private var questionFocused: Bool
    @State private var copiedMessageID: UUID?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if let title = viewModel.sourceTitle {
                        Text(title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ForEach(viewModel.messages) { message in
                        messageRow(message)
                    }

                    if viewModel.isAnswering {
                        pendingAnswerBubble
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(Self.bottomAnchorID)
                }
                .readableColumn()
                .padding(.top, 20)
                .padding(.bottom, 24)
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .onChange(of: viewModel.messages.count) { _, _ in
                proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func messageRow(_ message: ExtractViewModel.Message) -> some View {
        switch message.role {
        case .user:
            HStack(spacing: 0) {
                Spacer(minLength: 40)
                Text(message.text)
                    .textSelection(.enabled)
                    .accessibilityLabel("あなた: \(message.text)")
                    .padding(14)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                    .frame(maxWidth: 500, alignment: .trailing)
            }
            .frame(maxWidth: .infinity)
        case .assistant:
            HStack(spacing: 0) {
                assistantCard(message)
                Spacer(minLength: 20)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func assistantCard(_ message: ExtractViewModel.Message) -> some View {
        let isCopied = copiedMessageID == message.id
        return VStack(alignment: .leading, spacing: 10) {
            Text(message.text)
                .textSelection(.enabled)
                .accessibilityLabel("回答: \(message.text)")
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 16) {
                Button {
                    UIPasteboard.general.string = message.text
                    copiedMessageID = message.id
                } label: {
                    Label(
                        isCopied ? "コピー済み" : "コピー",
                        systemImage: isCopied ? "checkmark" : "doc.on.doc"
                    )
                    .frame(minHeight: 44)
                }
                .accessibilityLabel(isCopied ? "回答をコピーしました" : "回答をコピー")

                ShareLink(item: message.text) {
                    Label("共有", systemImage: "square.and.arrow.up")
                        .frame(minHeight: 44)
                }
            }
            .font(.footnote)
            .buttonStyle(.plain)
            .controlSize(.large)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        .frame(maxWidth: 580, alignment: .leading)
    }

    private var pendingAnswerBubble: some View {
        HStack {
            VStack(alignment: .leading, spacing: 10) {
                if viewModel.replyDraft.isEmpty {
                    ProgressView()
                } else {
                    Text(viewModel.replyDraft)
                        .textSelection(.enabled)
                }
                if let progress = viewModel.answerProgress {
                    Text(progress)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
            Spacer(minLength: 20)
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.isQuestionTooLong {
                Text("質問は\(ExtractViewModel.maxQuestionLength)字以内にしてください。")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if let error = viewModel.answerError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if case let .unavailable(reason) = status.availability {
                Text(reason.title)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            if ai.engine == .claude {
                SendNotice(text: "\(ai.model.displayName) を使います。文章を Anthropic に送信します。")
            }
            VoiceInputStatus(field: .question, voice: viewModel.voice)

            HStack(alignment: .bottom, spacing: 10) {
                TextField("追加で質問", text: $viewModel.questionText, axis: .vertical)
                    .lineLimit(1...4)
                    .submitLabel(.send)
                    .focused($questionFocused)
                    .onSubmit(send)
                    .disabled(viewModel.isAnswering)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(
                        Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                    .accessibilityLabel("追加の質問")

                if viewModel.isAnswering {
                    Button("停止", role: .cancel) { viewModel.cancelAnswer() }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                } else {
                    VoiceInputButton(field: .question, viewModel: viewModel, voice: viewModel.voice)
                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.headline)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!viewModel.canAsk || !status.isAvailable)
                    .accessibilityLabel("質問を送信")
                }
            }
        }
        .bottomActionBar()
    }

    private func send() {
        guard viewModel.canAsk, status.isAvailable else { return }
        questionFocused = false
        viewModel.ask()
    }
}
