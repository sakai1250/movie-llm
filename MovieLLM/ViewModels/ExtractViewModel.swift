import Foundation

@MainActor
final class ExtractViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case fetching
        case reading(current: Int, total: Int)
        case composing
        case done
        case failed(String)
    }

    @Published var urlText = ""
    @Published var pastedText = ""
    @Published var instruction = ExtractionPreset.all[0].instruction
    @Published var showPasteField = false

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var result = ""
    @Published private(set) var videoTitle: String?

    private let llm: LocalLLM
    private let fetcher: TranscriptFetching
    private var task: Task<Void, Never>?

    init(llm: LocalLLM, fetcher: TranscriptFetching) {
        self.llm = llm
        self.fetcher = fetcher
    }

    var isRunning: Bool {
        switch phase {
        case .fetching, .reading, .composing: return true
        case .idle, .done, .failed: return false
        }
    }

    /// 貼り付けた字幕があればそれを使い、なければ URL から取る。
    var hasSource: Bool {
        !pastedText.trimmed.isEmpty || YouTubeURL.videoID(from: urlText) != nil
    }

    var canStart: Bool {
        !isRunning && hasSource && !instruction.trimmed.isEmpty
    }

    var progressText: String? {
        switch phase {
        case .fetching: return "字幕を取得しています…"
        case let .reading(current, total): return "字幕を読んでいます（\(current)/\(total)）…"
        case .composing: return "結果をまとめています…"
        case .idle, .done, .failed: return nil
        }
    }

    func apply(_ preset: ExtractionPreset) {
        instruction = preset.instruction
    }

    func start() {
        guard canStart else { return }
        task = Task { await run() }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if isRunning { phase = .idle }
    }

    private func run() async {
        result = ""
        videoTitle = nil

        if case let .unavailable(reason) = llm.availability {
            phase = .failed(LLMError.unavailable(reason).errorDescription ?? reason.title)
            return
        }

        do {
            let transcript = try await loadTranscript()
            videoTitle = transcript.title
            let extractor = Extractor(llm: llm)
            let text = try await extractor.extract(
                from: transcript,
                instruction: instruction.trimmed,
                onProgress: { [weak self] progress in
                    switch progress {
                    case let .reading(current, total): self?.phase = .reading(current: current, total: total)
                    case .composing: self?.phase = .composing
                    }
                },
                onPartial: { [weak self] partial in self?.result = partial }
            )
            result = text
            phase = .done
        } catch is CancellationError {
            phase = .idle
        } catch let error as TranscriptError {
            showPasteField = true
            phase = .failed(error.errorDescription ?? "字幕を取得できませんでした。")
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func loadTranscript() async throws -> Transcript {
        let pasted = pastedText.trimmed
        if !pasted.isEmpty { return Transcript(pasted: pasted) }
        guard let videoID = YouTubeURL.videoID(from: urlText) else { throw TranscriptError.unplayable("URL が正しくありません") }
        phase = .fetching
        return try await fetcher.transcript(videoID: videoID)
    }
}
