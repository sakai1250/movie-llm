import Foundation

@MainActor
final class ExtractViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        /// 元の文章を用意している（字幕・ページ・音声認識）。文言は入力元によって変わる
        case loading(String)
        case reading(current: Int, total: Int)
        case composing
        case done
        case failed(String)
    }

    /// 何から文章を用意するか。貼り付け → ファイル → URL の順に優先する。
    enum Source: Equatable {
        case pasted(String)
        case file(URL)
        case youtube(String)
        case web(URL)
    }

    @Published var urlText = ""
    @Published var pastedText = ""
    @Published var instruction = ExtractionPreset.all[0].instruction
    @Published var showPasteField = false

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var result = ""
    @Published private(set) var sourceTitle: String?
    @Published private(set) var attachedFileName: String?

    private var attachedFile: URL?
    private let llm: LocalLLM
    private let youtube: TranscriptFetching
    private let web: WebPageFetching
    private let speech: MediaTranscribing
    private var task: Task<Void, Never>?

    init(llm: LocalLLM, youtube: TranscriptFetching, web: WebPageFetching, speech: MediaTranscribing) {
        self.llm = llm
        self.youtube = youtube
        self.web = web
        self.speech = speech
    }

    // MARK: - 入力

    var source: Source? {
        let pasted = pastedText.trimmed
        if !pasted.isEmpty { return .pasted(pasted) }
        if let attachedFile { return .file(attachedFile) }
        if let id = YouTubeURL.videoID(from: urlText) { return .youtube(id) }
        if let url = WebURL.url(from: urlText) { return .web(url) }
        return nil
    }

    var canStart: Bool { !isRunning && source != nil && !instruction.trimmed.isEmpty }

    var isRunning: Bool {
        switch phase {
        case .loading, .reading, .composing: return true
        case .idle, .done, .failed: return false
        }
    }

    var progressText: String? {
        switch phase {
        case let .loading(message): return message
        case let .reading(current, total): return "文章を読んでいます（\(current)/\(total)）…"
        case .composing: return "結果をまとめています…"
        case .idle, .done, .failed: return nil
        }
    }

    func apply(_ preset: ExtractionPreset) {
        instruction = preset.instruction
    }

    /// 選んだ動画・音声ファイルを取り込む。URL の入力は消す（ファイルが優先されるため）。
    func attach(file: URL, displayName: String) {
        removeFile()
        attachedFile = file
        attachedFileName = displayName
        urlText = ""
    }

    func removeFile() {
        if let attachedFile { ImportedFiles.remove(attachedFile) }
        attachedFile = nil
        attachedFileName = nil
    }

    // MARK: - 実行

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
        sourceTitle = nil

        if case let .unavailable(reason) = llm.availability {
            phase = .failed(LLMError.unavailable(reason).errorDescription ?? reason.title)
            return
        }

        do {
            let transcript = try await loadTranscript()
            sourceTitle = transcript.title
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
        } catch let error as SourceError {
            showPasteField = true
            phase = .failed(error.errorDescription ?? "文章を用意できませんでした。")
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func loadTranscript() async throws -> Transcript {
        guard let source else { throw SourceError.malformed }
        switch source {
        case let .pasted(text):
            return Transcript(pasted: text)
        case let .youtube(id):
            phase = .loading("字幕を取得しています…")
            return try await youtube.transcript(videoID: id)
        case let .web(url):
            phase = .loading("ページを読み込んでいます…")
            return try await web.page(url: url)
        case let .file(url):
            phase = .loading("音声を文字に起こしています（初回は音声認識の準備で時間がかかります）…")
            return try await speech.transcribe(fileURL: url)
        }
    }
}
