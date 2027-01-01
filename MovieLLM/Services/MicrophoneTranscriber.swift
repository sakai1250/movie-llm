import AVFoundation
import Foundation
import Speech

/// Turns speech into text while the user is still talking. Use one instance per dictation.
protocol LiveTranscribing: AnyObject, Sendable {
    /// Each element is everything recognized so far.
    func start() async throws -> AsyncThrowingStream<String, Error>
    func finish() async
    func cancel() async
}

enum VoiceInputError: LocalizedError, Equatable {
    case microphoneDenied
    case microphoneUnavailable
    case speechUnavailable

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            return "マイクを使えません。「設定」アプリの「動画ぬき出し」でマイクを許可してください。"
        case .microphoneUnavailable:
            return "マイクの音声を取り込めませんでした。接続を確認して、もう一度お試しください。"
        case .speechUnavailable:
            return "この端末では音声入力を利用できません。キーボードの音声入力をお試しください。"
        }
    }
}

/// Recognizes Japanese from the microphone with Apple's on-device model.
actor MicrophoneTranscriber: LiveTranscribing {
    private let engine = AVAudioEngine()
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var observers: [NSObjectProtocol] = []
    private var isCapturing = false
    private var isCancelled = false

    func start() async throws -> AsyncThrowingStream<String, Error> {
        guard await AVAudioApplication.requestRecordPermission() else {
            throw VoiceInputError.microphoneDenied
        }
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "ja-JP"))
        else { throw VoiceInputError.speechUnavailable }

        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw VoiceInputError.speechUnavailable
        }
        try checkNotCancelled()

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        let (sequence, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        input = continuation
        try await analyzer.start(inputSequence: sequence)
        try checkNotCancelled()
        try startCapture(format: format, into: continuation)
        return Self.snapshots(of: transcriber)
    }

    func finish() async {
        stopCapture()
        do {
            try await analyzer?.finalizeAndFinishThroughEndOfInput()
        } catch {
            await analyzer?.cancelAndFinishNow()
        }
    }

    func cancel() async {
        isCancelled = true
        stopCapture()
        await analyzer?.cancelAndFinishNow()
    }

    private func checkNotCancelled() throws {
        if isCancelled || Task.isCancelled { throw CancellationError() }
    }

    private func startCapture(format: AVAudioFormat, into continuation: AsyncStream<AnalyzerInput>.Continuation) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default)
        try session.setActive(true)
        isCapturing = true

        let source = engine.inputNode.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0,
              let converter = BufferConverter(from: source, to: format)
        else {
            stopCapture()
            throw VoiceInputError.microphoneUnavailable
        }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: source) { @Sendable buffer, _ in
            if let converted = converter.convert(buffer) {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            stopCapture()
            throw VoiceInputError.microphoneUnavailable
        }
        observeInterruptions()
    }

    /// A phone call or an unplugged headset stops the engine. Keep what was said until then.
    private func observeInterruptions() {
        let names: [(Notification.Name, AnyObject)] = [
            (AVAudioSession.interruptionNotification, AVAudioSession.sharedInstance()),
            (.AVAudioEngineConfigurationChange, engine),
        ]
        observers = names.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
                Task { await self?.finishIfStopped() }
            }
        }
    }

    private func finishIfStopped() async {
        guard isCapturing, !engine.isRunning else { return }
        await finish()
    }

    private func stopCapture() {
        input?.finish()
        input = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard isCapturing else { return }
        isCapturing = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func snapshots(of transcriber: SpeechTranscriber) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var confirmed = ""
                do {
                    for try await result in transcriber.results {
                        let text = String(result.text.characters)
                        if result.isFinal {
                            confirmed += text
                        }
                        continuation.yield(result.isFinal ? confirmed : confirmed + text)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Converts microphone buffers to the format the recognizer expects. Called only from the audio thread.
private final class BufferConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let format: AVAudioFormat

    init?(from source: AVAudioFormat, to format: AVAudioFormat) {
        guard let converter = AVAudioConverter(from: source, to: format) else { return nil }
        converter.primeMethod = .none
        self.converter = converter
        self.format = format
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var isConsumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if isConsumed {
                status.pointee = .noDataNow
                return nil
            }
            isConsumed = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil && output.frameLength > 0 ? output : nil
    }
}
