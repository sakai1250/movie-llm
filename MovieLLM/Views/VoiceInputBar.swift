import SwiftUI

/// A microphone button with a line of text that shows a hint, the recording state or an error.
struct VoiceInputBar: View {
    let field: VoiceInputController.Field
    let hint: String
    @ObservedObject var viewModel: ExtractViewModel
    @ObservedObject var voice: VoiceInputController

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VoiceInputStatus(field: field, hint: hint, voice: voice)
                .frame(maxWidth: .infinity, alignment: .leading)
            VoiceInputButton(field: field, viewModel: viewModel, voice: voice)
        }
        .onDisappear {
            if voice.activeField == field { voice.finish() }
        }
    }
}

struct VoiceInputStatus: View {
    let field: VoiceInputController.Field
    var hint: String?
    @ObservedObject var voice: VoiceInputController

    var body: some View {
        if voice.activeField == field {
            Text(activeText)
                .font(.footnote)
                .foregroundStyle(.red)
        } else if let failure = voice.failure, failure.field == field {
            Text(failure.message)
                .font(.footnote)
                .foregroundStyle(.orange)
        } else if let hint {
            Text(hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var activeText: String {
        switch voice.phase {
        case .preparing: return "マイクを準備しています（初回は時間がかかります）…"
        case .finishing: return "文字にしています…"
        case .idle, .listening: return "聞き取り中です。ボタンを押すと終わります。"
        }
    }
}

struct VoiceInputButton: View {
    let field: VoiceInputController.Field
    @ObservedObject var viewModel: ExtractViewModel
    @ObservedObject var voice: VoiceInputController

    private var isActive: Bool { voice.activeField == field }

    var body: some View {
        Button {
            viewModel.toggleVoice(for: field)
        } label: {
            Image(systemName: isActive ? "stop.circle.fill" : "mic.fill")
                .font(.title3)
                .foregroundStyle(isActive ? Color.red : Color.accentColor)
                .symbolEffect(.pulse, isActive: isActive)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isActive && voice.phase == .finishing)
        .accessibilityLabel(isActive ? "音声入力を終える" : "音声で入力")
    }
}
