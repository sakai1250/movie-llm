import Foundation

extension ExtractViewModel {
    /// Starts dictating into a field, or ends the dictation already running there.
    func toggleVoice(for field: VoiceInputController.Field) {
        if voice.activeField == field {
            voice.finish()
            return
        }
        let base = voiceBase(for: field)
        var lastText = text(of: field)
        voice.begin(field) { [weak self] spoken in
            guard let self else { return }
            // The user typed while talking. Keep the typed text and stop listening.
            guard self.text(of: field) == lastText else {
                self.voice.abort()
                return
            }
            lastText = base.isEmpty ? spoken : base + "\n" + spoken
            self.setText(lastText, for: field)
        }
    }

    private func text(of field: VoiceInputController.Field) -> String {
        switch field {
        case .instruction: return instruction
        case .question: return questionText
        case .sourceText: return pastedText
        }
    }

    /// Text to keep in front of the dictation. An untouched preset is replaced, not extended.
    private func voiceBase(for field: VoiceInputController.Field) -> String {
        switch field {
        case .instruction:
            let isPreset = ExtractionPreset.all.contains { $0.instruction == instruction }
            return isPreset ? "" : instruction.trimmed
        case .question:
            return questionText.trimmed
        case .sourceText:
            return pastedText.trimmed
        }
    }

    private func setText(_ text: String, for field: VoiceInputController.Field) {
        switch field {
        case .instruction: instruction = text
        case .question: questionText = text
        case .sourceText: pastedText = text
        }
    }
}
