import SwiftUI

struct ExtractView: View {
    @ObservedObject var viewModel: ExtractViewModel
    @EnvironmentObject private var status: LLMStatus
    @EnvironmentObject private var ai: AISettings
    @EnvironmentObject private var tutorial: TutorialController
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if viewModel.hasConversation {
                ConversationView(viewModel: viewModel)
            } else {
                setupView
            }
        }
        .navigationTitle("動画ぬき出し")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.hasConversation {
                ToolbarItem(placement: .topBarLeading) {
                    Button("新規") {
                        viewModel.newConversation()
                    }
                }
            }
        }
        .onAppear { status.refresh() }
        // Locking the screen suspends the app and drops a long request, such as Gemini reading a video.
        .onChange(of: viewModel.isRunning) { _, running in
            UIApplication.shared.isIdleTimerDisabled = running
        }
    }

    private var setupView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if case let .unavailable(reason) = status.availability {
                        UnavailableBanner(reason: reason)
                    }
                    SourceInputView(viewModel: viewModel, focused: $focused)
                        .spotlightTarget(.source)
                        .id(TutorialController.Step.source)

                    instructionSection
                        .spotlightTarget(.instruction)
                        .id(TutorialController.Step.instruction)

                    ExtractResultView(viewModel: viewModel)
                }
                .readableColumn()
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .onChange(of: tutorial.isPresented) { _, presented in
                if presented {
                    focused = false
                    scrollToStep(tutorial.currentStep, with: proxy)
                }
            }
            .onChange(of: tutorial.currentStep) { _, step in
                if tutorial.isPresented {
                    focused = false
                    scrollToStep(step, with: proxy)
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) { runBar }
        .scrollDismissesKeyboard(.interactively)
    }

    private func scrollToStep(_ step: TutorialController.Step, with proxy: ScrollViewProxy) {
        switch step {
        case .source:
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(TutorialController.Step.source, anchor: .top)
            }
        case .instruction:
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(TutorialController.Step.instruction, anchor: .center)
            }
        case .run, .history:
            break
        }
    }

    private var instructionSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("取り出したいこと")
                .font(.headline)

            FlowLayout(spacing: 8) {
                ForEach(ExtractionPreset.all) { preset in
                    ChipButton(
                        title: preset.title,
                        isSelected: viewModel.instruction == preset.instruction
                    ) {
                        viewModel.apply(preset)
                    }
                }
            }

            TextEditor(text: $viewModel.instruction)
                .frame(minHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                .focused($focused)
                .accessibilityLabel("取り出したいこと")

            VoiceInputBar(
                field: .instruction,
                hint: "ひな形を選ぶか、指示を入力してください。マイクで話しても入力できます。",
                viewModel: viewModel,
                voice: viewModel.voice
            )
        }
        .sectionCard()
        .disabled(viewModel.isRunning)
    }

    private var runBar: some View {
        VStack(spacing: 10) {
            if case let .failed(message) = viewModel.phase {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if viewModel.isRunning {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.progressText ?? "処理中…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                    Spacer(minLength: 8)
                    Button("停止", role: .cancel) { viewModel.cancel() }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                }
                .accessibilityElement(children: .contain)
            } else {
                Button {
                    focused = false
                    viewModel.start()
                } label: {
                    Text("ぬき出す")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .disabled(!viewModel.canStart || !status.isAvailable)
                .spotlightTarget(.run)

                if case .youtube = viewModel.source {
                    SendNotice(text: "\(ai.videoModel.displayName) が動画を読み取ります。動画の URL を Google に送信します。")
                }
                if ai.engine == .claude {
                    SendNotice(text: "\(ai.model.displayName) を使います。文章を Anthropic に送信します。")
                }
            }
        }
        .bottomActionBar()
    }
}

/// Reminds the user that the next action sends something off the device.
struct SendNotice: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "icloud.and.arrow.up")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct UnavailableBanner: View {
    let reason: LLMUnavailableReason

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(reason.title, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.bold())
            Text(reason.guidance)
                .font(.footnote)
            if reason == .deviceNotEligible {
                Text("Claude の API キーをお持ちなら、「設定」の「使う AI」で Claude を選ぶとこの端末でも使えます。")
                    .font(.footnote)
            }
        }
        .foregroundStyle(.orange)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }
}
