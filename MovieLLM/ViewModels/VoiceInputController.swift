import Foundation

/// Runs one dictation at a time and hands the recognized text to the field that asked for it.
@MainActor
final class VoiceInputController: ObservableObject {
    enum Field: Hashable {
        case instruction, question, sourceText
    }

    enum Phase: Equatable {
        case idle, preparing, listening, finishing
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var activeField: Field?
    @Published private(set) var failure: (field: Field, message: String)?

    private let makeTranscriber: () -> LiveTranscribing
    private var transcriber: LiveTranscribing?
    private var task: Task<Void, Never>?
    private var sessionID: UUID?
    /// Releasing the microphone takes a moment. The next dictation starts only after it is done.
    private var teardown: Task<Void, Never>?

    init(makeTranscriber: @escaping () -> LiveTranscribing) {
        self.makeTranscriber = makeTranscriber
    }

    func begin(_ field: Field, onText: @escaping (String) -> Void) {
        abort()
        let id = UUID()
        let transcriber = makeTranscriber()
        sessionID = id
        self.transcriber = transcriber
        activeField = field
        failure = nil
        phase = .preparing

        let teardown = teardown
        task = Task { [weak self] in
            do {
                await teardown?.value
                try Task.checkCancellation()
                let updates = try await transcriber.start()
                guard let self, self.sessionID == id else {
                    await transcriber.cancel()
                    return
                }
                if self.phase == .preparing {
                    self.phase = .listening
                }
                for try await text in updates {
                    guard self.sessionID == id else { return }
                    if !text.trimmed.isEmpty {
                        onText(text.trimmed)
                    }
                }
                // Recognition can also end by itself, so make sure the microphone is off.
                await transcriber.cancel()
                self.end(id, error: nil)
            } catch {
                await transcriber.cancel()
                self?.end(id, error: error)
            }
        }
    }

    /// Stops listening and waits for the last words to be recognized.
    func finish() {
        switch phase {
        case .listening:
            phase = .finishing
            let transcriber = transcriber
            Task { await transcriber?.finish() }
        case .preparing:
            abort()
        case .idle, .finishing:
            break
        }
    }

    /// Stops at once. The text shown so far stays, and nothing is written after this.
    func abort() {
        guard sessionID != nil else { return }
        let transcriber = transcriber
        task?.cancel()
        reset()
        let previous = teardown
        teardown = Task {
            await previous?.value
            await transcriber?.cancel()
        }
    }

    private func end(_ id: UUID, error: Error?) {
        guard sessionID == id else { return }
        if let error, !(error is CancellationError), let activeField {
            failure = (activeField, error.localizedDescription)
        }
        reset()
    }

    private func reset() {
        sessionID = nil
        transcriber = nil
        task = nil
        activeField = nil
        phase = .idle
    }
}
