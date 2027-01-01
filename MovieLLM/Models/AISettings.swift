import UIKit

enum AIEngine: String, CaseIterable, Identifiable, Sendable {
    case onDevice, claude

    var id: Self { self }
    var title: String { self == .onDevice ? "端末内（Apple Intelligence）" : "Claude（自分の API キー）" }
}

/// Which AI processes the text. The default never sends text off the device.
@MainActor
final class AISettings: ObservableObject {
    /// Set to `.claude` only after the user agrees to send text to Anthropic.
    @Published var engine: AIEngine {
        didSet { defaults.set(engine.rawValue, forKey: Self.engineKey); onChange?() }
    }
    @Published var model: ClaudeModel {
        didSet { defaults.set(model.rawValue, forKey: Self.modelKey) }
    }
    @Published private(set) var hasAPIKey: Bool
    /// Gemini only reads YouTube videos. Saving its key is the consent to send video addresses to Google.
    @Published var videoModel: GeminiModel {
        didSet { defaults.set(videoModel.rawValue, forKey: Self.videoModelKey) }
    }
    @Published private(set) var hasVideoKey: Bool

    var onChange: (() -> Void)?

    private static let engineKey = "aiEngine"
    private static let modelKey = "claudeModel"
    private static let videoModelKey = "geminiModel"
    private static let installedKey = "hasPreparedKeychain"

    private let keys: APIKeyStoring
    private let videoKeys: APIKeyStoring
    private let defaults: UserDefaults

    init(
        keys: APIKeyStoring = KeychainAPIKeyStore(),
        videoKeys: APIKeyStoring = KeychainAPIKeyStore(account: KeychainAPIKeyStore.geminiAccount),
        defaults: UserDefaults = .standard
    ) {
        self.keys = keys
        self.videoKeys = videoKeys
        self.defaults = defaults
        // The Keychain outlives the app, so a key from a deleted install is removed here.
        // Before the first unlock after a restart the flag cannot be read, so its absence means nothing.
        if UIApplication.shared.isProtectedDataAvailable, !defaults.bool(forKey: Self.installedKey) {
            keys.delete()
            videoKeys.delete()
            defaults.set(true, forKey: Self.installedKey)
        }
        engine = defaults.string(forKey: Self.engineKey).flatMap(AIEngine.init) ?? .onDevice
        model = defaults.string(forKey: Self.modelKey).flatMap(ClaudeModel.init) ?? .opus
        hasAPIKey = keys.read() != nil
        videoModel = defaults.string(forKey: Self.videoModelKey).flatMap(GeminiModel.init) ?? .helium
        hasVideoKey = videoKeys.read() != nil
    }

    /// The Keychain cannot be read while the device is locked, so check again when the app opens.
    func refresh() {
        let found = keys.read() != nil
        if found != hasAPIKey { hasAPIKey = found }
        let foundVideo = videoKeys.read() != nil
        if foundVideo != hasVideoKey { hasVideoKey = foundVideo }
    }

    var claude: ClaudeLLM { ClaudeLLM(model: model, apiKey: keys.read()) }

    var currentLLM: LLMClient {
        switch engine {
        case .onDevice: return AppleIntelligenceLLM()
        case .claude: return claude
        }
    }

    /// The Keychain is read only when a key is saved, so drawing the screen without one costs nothing.
    var videoReader: GeminiVideoReader {
        GeminiVideoReader(model: videoModel, apiKey: hasVideoKey ? videoKeys.read() : nil)
    }

    static func isPlausibleKey(_ text: String) -> Bool {
        let key = text.trimmed
        return key.hasPrefix("sk-ant-") && key.allSatisfy { $0.isASCII && !$0.isWhitespace }
    }

    func saveKey(_ text: String) throws {
        try keys.write(text.trimmed)
        hasAPIKey = true
        onChange?()
    }

    func deleteKey() {
        keys.delete()
        hasAPIKey = false
        onChange?()
    }

    /// Google does not document one key format, so this only rejects text that cannot be a key.
    static func isPlausibleVideoKey(_ text: String) -> Bool {
        let key = text.trimmed
        return key.count >= 20 && !key.hasPrefix("sk-ant-") && key.allSatisfy { $0.isASCII && !$0.isWhitespace }
    }

    func saveVideoKey(_ text: String) throws {
        try videoKeys.write(text.trimmed)
        hasVideoKey = true
    }

    func deleteVideoKey() {
        videoKeys.delete()
        hasVideoKey = false
    }
}
