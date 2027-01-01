import Foundation

@MainActor
final class ExtractViewModel: ObservableObject {
    static let maxQuestionLength = 200

    struct Message: Identifiable, Codable, Equatable, Sendable {
        enum Role: String, Codable, Sendable {
            case user
            case assistant
        }

        let id: UUID
        let role: Role
        let text: String

        init(id: UUID = UUID(), role: Role, text: String) {
            self.id = id
            self.role = role
            self.text = text
        }
    }

    enum InputKind: String, CaseIterable, Identifiable {
        case url, file, text

        var id: Self { self }
        var title: String {
            switch self {
            case .url: return "URL"
            case .file: return "ファイル"
            case .text: return "文章"
            }
        }
    }

    enum Phase: Equatable {
        case idle
        case loading(String)
        case reading(current: Int, total: Int)
        case composing
        case done
        case failed(String)
    }

    enum Source: Equatable {
        case pasted(String)
        case file(URL)
        case web(URL)
        case youtube(URL)
    }

    private struct ActiveExtraction {
        let id: UUID
        let task: Task<Void, Never>
    }

    private struct PendingAnswer {
        let id: UUID
        let question: String
        let task: Task<Void, Never>
    }

    @Published var urlText = ""
    @Published var pastedText = ""
    @Published var instruction = ExtractionPreset.all[0].instruction
    @Published var inputKind: InputKind = .url
    @Published var questionText = ""

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var result = ""
    @Published private(set) var sourceTitle: String?
    @Published private(set) var attachedFileName: String?
    @Published private(set) var messages: [Message] = []
    @Published private(set) var isAnswering = false
    @Published private(set) var answerProgress: String?
    @Published private(set) var replyDraft = ""
    @Published private(set) var answerError: String?
    @Published private(set) var history: [SavedSession] = []
    @Published private(set) var currentSessionID: UUID?

    let voice: VoiceInputController

    /// Read once per extraction or answer, so switching the AI never affects one in progress.
    private let currentLLM: @MainActor () -> LLMClient
    private let currentVideoReader: @MainActor () -> YouTubeVideoReading
    private let web: WebPageFetching
    private let speech: MediaTranscribing
    private let sessions: SessionStoring

    private var attachedFile: URL?
    private var threadTranscript: Transcript?
    private var currentSessionTitle: String?
    private var activeExtraction: ActiveExtraction?
    private var pendingAnswer: PendingAnswer?
    /// The last video Gemini read. A retry after a failed extraction reuses it,
    /// so the same video is not sent and counted against the user's quota twice.
    private var lastVideo: (page: URL, transcript: Transcript)?

    init(
        llm: @autoclosure @escaping @MainActor () -> LLMClient,
        web: WebPageFetching,
        speech: MediaTranscribing,
        video: @autoclosure @escaping @MainActor () -> YouTubeVideoReading = NoVideoReader(),
        sessions: SessionStoring = InMemorySessionStore(),
        voice: VoiceInputController? = nil
    ) {
        self.currentLLM = llm
        self.currentVideoReader = video
        self.voice = voice ?? VoiceInputController { MicrophoneTranscriber() }
        self.web = web
        self.speech = speech
        self.sessions = sessions
        self.history = sessions.loadAll()
    }

    var source: Source? {
        switch inputKind {
        case .text:
            let pasted = pastedText.trimmed
            return pasted.isEmpty ? nil : .pasted(pasted)
        case .file:
            return attachedFile.map(Source.file)
        case .url:
            // The app never reads YouTube itself. Gemini reads a video when the user saved a key;
            // otherwise the user pastes the transcript.
            if let video = youtubeVideo {
                return currentVideoReader().isReady ? .youtube(video) : nil
            }
            guard youtubePage == nil else { return nil }
            return WebURL.url(from: urlText).map(Source.web)
        }
    }

    var youtubePage: URL? {
        inputKind == .url ? YouTubeURL.page(from: urlText) : nil
    }

    /// The address of one video, which Gemini can read. Channels and playlists have none.
    var youtubeVideo: URL? {
        guard let page = youtubePage, YouTubeURL.videoID(from: urlText) != nil else { return nil }
        return page
    }

    var hasConversation: Bool { threadTranscript != nil && !messages.isEmpty }
    var isQuestionTooLong: Bool { questionText.trimmed.count > Self.maxQuestionLength }

    var canStart: Bool {
        !hasConversation && !isRunning && source != nil && !instruction.trimmed.isEmpty
    }

    var canAsk: Bool {
        let trimmed = questionText.trimmed
        return hasConversation && !isAnswering && !trimmed.isEmpty && trimmed.count <= Self.maxQuestionLength
    }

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
        voice.abort()
        instruction = preset.instruction
    }

    func attach(file: URL, displayName: String) {
        releaseAttachedFile()
        attachedFile = file
        attachedFileName = displayName
        inputKind = .file
    }

    func removeFile() {
        releaseAttachedFile()
        if inputKind == .file {
            inputKind = .url
        }
    }

    func start() {
        guard canStart, let source else { return }
        voice.abort()
        let request = instruction.trimmed
        let id = UUID()
        phase = .loading("準備しています…")
        let task = Task<Void, Never> { [weak self] in
            await self?.runExtraction(source: source, instruction: request, id: id)
        }
        activeExtraction = ActiveExtraction(id: id, task: task)
    }

    func cancel() {
        activeExtraction?.task.cancel()
        activeExtraction = nil
        if isRunning {
            phase = .idle
        }
    }

    func ask() {
        guard canAsk, let transcript = threadTranscript else { return }
        voice.abort()
        let llm = currentLLM()
        if case let .unavailable(reason) = llm.availability {
            answerError = LLMError.unavailable(reason).errorDescription
            return
        }

        let question = questionText.trimmed
        let previousAnswer = messages.last(where: { $0.role == .assistant })?.text ?? result
        let message = Message(role: .user, text: question)

        messages.append(message)
        questionText = ""
        replyDraft = ""
        answerError = nil
        answerProgress = "元の文章を確認しています…"
        isAnswering = true

        let task = Task<Void, Never> { [weak self] in
            await self?.runFollowUp(
                question: question,
                previousAnswer: previousAnswer,
                transcript: transcript,
                llm: llm,
                id: message.id
            )
        }
        pendingAnswer = PendingAnswer(id: message.id, question: question, task: task)
    }

    func cancelAnswer() {
        guard let pending = pendingAnswer else { return }
        pending.task.cancel()
        rollBackAnswer(id: pending.id, error: nil)
    }

    func newConversation() {
        voice.abort()
        cancelAnswer()
        cancel()
        releaseAttachedFile()
        urlText = ""
        pastedText = ""
        instruction = ExtractionPreset.all[0].instruction
        inputKind = .url
        questionText = ""
        answerError = nil
        threadTranscript = nil
        lastVideo = nil
        currentSessionID = nil
        currentSessionTitle = nil
        messages = []
        result = ""
        sourceTitle = nil
        phase = .idle
    }

    func resume(_ session: SavedSession) {
        voice.abort()
        cancelAnswer()
        cancel()
        releaseAttachedFile()
        currentSessionID = session.id
        currentSessionTitle = session.title
        threadTranscript = session.transcript
        messages = session.messages
        sourceTitle = session.transcript.title ?? session.title
        result = session.messages.last(where: { $0.role == .assistant })?.text ?? ""
        questionText = ""
        answerError = nil
        phase = .done
    }

    func deleteSession(id: UUID) {
        history.removeAll { $0.id == id }
        sessions.save(history)
        if currentSessionID == id {
            newConversation()
        }
    }

    func deleteSessions(at offsets: IndexSet) {
        let removedIDs = Set(offsets.map { history[$0].id })
        for index in offsets.sorted(by: >) {
            history.remove(at: index)
        }
        sessions.save(history)
        if let currentSessionID, removedIDs.contains(currentSessionID) {
            newConversation()
        }
    }

    func clearHistory() {
        let hadActiveSession = currentSessionID != nil
        history = []
        sessions.save([])
        if hadActiveSession {
            newConversation()
        }
    }

    private func persistCurrentSession() {
        guard let id = currentSessionID,
              let transcript = threadTranscript,
              !messages.isEmpty
        else { return }

        let title = currentSessionTitle ?? SavedSession.makeTitle(
            transcript: transcript,
            fileName: attachedFileName,
            urlText: urlText
        )
        currentSessionTitle = title

        let record = SavedSession(
            id: id,
            title: title,
            updatedAt: Date(),
            transcript: transcript,
            messages: messages
        )
        history.removeAll { $0.id == id }
        history.insert(record, at: 0)
        sessions.save(history)
    }

    private func releaseAttachedFile() {
        if let attachedFile {
            ImportedFiles.remove(attachedFile)
        }
        attachedFile = nil
        attachedFileName = nil
    }

    private func isCurrentExtraction(_ id: UUID) -> Bool {
        activeExtraction?.id == id
    }

    private func runExtraction(source: Source, instruction: String, id: UUID) async {
        defer {
            if isCurrentExtraction(id) {
                activeExtraction = nil
            }
        }
        guard isCurrentExtraction(id) else { return }
        result = ""
        sourceTitle = nil

        let llm = currentLLM()
        if case let .unavailable(reason) = llm.availability {
            phase = .failed(LLMError.unavailable(reason).errorDescription ?? reason.title)
            return
        }

        do {
            let transcript = try await loadTranscript(from: source)
            try Task.checkCancellation()
            guard isCurrentExtraction(id) else { return }

            sourceTitle = transcript.title
            let extractor = Extractor(llm: llm)
            let text = try await extractor.extract(
                from: transcript,
                instruction: instruction,
                onProgress: { [weak self] progress in
                    guard let self, self.isCurrentExtraction(id) else { return }
                    switch progress {
                    case let .reading(current, total):
                        self.phase = .reading(current: current, total: total)
                    case .composing:
                        self.phase = .composing
                    }
                },
                onPartial: { [weak self] partial in
                    guard let self, self.isCurrentExtraction(id) else { return }
                    self.result = partial
                }
            )
            guard isCurrentExtraction(id) else { return }
            result = text
            threadTranscript = transcript
            currentSessionID = UUID()
            // A file that is attached but was not the source must not name the session.
            var fileName: String?
            if case .file = source { fileName = attachedFileName }
            currentSessionTitle = SavedSession.makeTitle(
                transcript: transcript,
                fileName: fileName,
                urlText: urlText
            )
            messages = [
                Message(role: .user, text: instruction),
                Message(role: .assistant, text: text),
            ]
            persistCurrentSession()
            phase = .done
        } catch is CancellationError {
            if isCurrentExtraction(id) {
                phase = .idle
            }
        } catch let error as SourceError {
            guard isCurrentExtraction(id), !Task.isCancelled else { return }
            inputKind = .text
            phase = .failed(error.errorDescription ?? "文章を用意できませんでした。")
        } catch {
            guard isCurrentExtraction(id), !Task.isCancelled else { return }
            result = ""
            phase = .failed(error.localizedDescription)
        }
    }

    private func loadTranscript(from source: Source) async throws -> Transcript {
        switch source {
        case let .pasted(text):
            return Transcript(pasted: text)
        case let .web(url):
            phase = .loading("ページを読み込んでいます…")
            return try await web.page(url: url)
        case let .file(url):
            phase = .loading("音声を文字に起こしています（初回は準備に時間がかかります）…")
            return try await speech.transcribe(fileURL: url)
        case let .youtube(url):
            if let lastVideo, lastVideo.page == url { return lastVideo.transcript }
            phase = .loading("Gemini が動画を読んでいます。数分かかることがあります。アプリは開いたままにしてください。")
            let transcript = try await currentVideoReader().transcript(of: url)
            lastVideo = (url, transcript)
            return transcript
        }
    }

    private func runFollowUp(
        question: String,
        previousAnswer: String,
        transcript: Transcript,
        llm: LLMClient,
        id: UUID
    ) async {
        let extractor = Extractor.followUp(llm: llm)
        let instruction = Prompts.followUpInstruction(question: question, previousAnswer: previousAnswer)

        do {
            let text = try await extractor.extract(
                from: transcript,
                instruction: instruction,
                onProgress: { [weak self] progress in
                    guard let self, self.pendingAnswer?.id == id else { return }
                    switch progress {
                    case let .reading(current, total):
                        self.answerProgress = "元の文章を確認中（\(current)/\(total)）"
                    case .composing:
                        self.answerProgress = "回答中…"
                    }
                },
                onPartial: { [weak self] partial in
                    guard let self, self.pendingAnswer?.id == id else { return }
                    self.replyDraft = partial
                }
            )
            completeAnswer(text, id: id)
        } catch ExtractionError.nothingFound {
            completeAnswer("元の文章では確認できませんでした。", id: id)
        } catch is CancellationError {
            rollBackAnswer(id: id, error: nil)
        } catch {
            rollBackAnswer(id: id, error: error.localizedDescription)
        }
    }

    private func completeAnswer(_ text: String, id: UUID) {
        guard pendingAnswer?.id == id else { return }
        messages.append(Message(role: .assistant, text: text))
        clearPendingAnswerState()
        persistCurrentSession()
    }

    private func rollBackAnswer(id: UUID, error: String?) {
        guard let pending = pendingAnswer, pending.id == id else { return }
        messages.removeAll { $0.id == id }
        questionText = pending.question
        clearPendingAnswerState()
        answerError = error
    }

    private func clearPendingAnswerState() {
        pendingAnswer = nil
        isAnswering = false
        answerProgress = nil
        replyDraft = ""
    }
}
