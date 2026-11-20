import SwiftUI

struct ExtractView: View {
    @ObservedObject var viewModel: ExtractViewModel
    @EnvironmentObject private var status: LLMStatus
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if case let .unavailable(reason) = status.availability {
                    UnavailableBanner(reason: reason)
                }
                SourceInputView(viewModel: viewModel, focused: $focused)
                instructionSection
                runSection
                ExtractResultView(viewModel: viewModel)
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("動画ぬき出し")
        .onAppear { status.refresh() }
    }

    // MARK: - 指示

    private var instructionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("取り出したいこと").font(.headline)
            FlowLayout {
                ForEach(ExtractionPreset.all) { preset in
                    ChipButton(title: preset.title, isSelected: viewModel.instruction == preset.instruction) {
                        viewModel.apply(preset)
                    }
                }
            }
            TextEditor(text: $viewModel.instruction)
                .frame(minHeight: 90, maxHeight: 160)
                .padding(4)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                .focused($focused)
        }
    }

    // MARK: - 実行

    private var runSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.isRunning {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(viewModel.progressText ?? "").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button("止める", role: .cancel) { viewModel.cancel() }
                }
            } else {
                Button {
                    focused = false
                    viewModel.start()
                } label: {
                    Label("ぬき出す", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!viewModel.canStart || !status.isAvailable)
            }
            if case let .failed(message) = viewModel.phase {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
    }
}

/// 端末内 AI が使えないときに、理由と対処を出す。
struct UnavailableBanner: View {
    let reason: LLMUnavailableReason

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(reason.title, systemImage: "exclamationmark.triangle.fill").font(.subheadline.bold())
            Text(reason.guidance).font(.footnote)
        }
        .foregroundStyle(.orange)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
