import Foundation

/// Turns a YouTube video into text. The app itself requests nothing from YouTube.
protocol YouTubeVideoReading {
    var isReady: Bool { get }
    func transcript(of page: URL) async throws -> Transcript
}

/// Used when no Gemini API key is saved.
struct NoVideoReader: YouTubeVideoReading {
    var isReady: Bool { false }

    func transcript(of page: URL) async throws -> Transcript {
        throw GeminiError.missingKey
    }
}

enum GeminiModel: String, CaseIterable, Identifiable, Sendable {
    /// The model Google's own YouTube example uses.
    case helium = "gemini-helium"
    case flash = "gemini-3.8-flash"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .helium: return "Gemini Helium"
        case .flash: return "Gemini 3.8 Flash"
        }
    }
}

/// Sends a public YouTube address to the Gemini Interactions API with the user's own key.
/// Google reads the video and returns what is said and shown in it.
struct GeminiVideoReader: YouTubeVideoReading {
    static let baseURL = URL(string: "https://generativelanguage.googleapis.com/v1beta")!

    static let prompt = """
    この動画の内容を、あとで動画を見ずに材料や手順や要点を取り出せるように、文章に書き出してください。
    - 話されている内容を、話された順に、省略せずに書く。分量、数値、固有名詞、手順はそのまま残す。
    - 話されている言語のまま書く。翻訳しない。
    - 画面にだけ表示される文字（テロップ、材料表、図の数値）も、出てきた位置に書く。
    - 話し声がない部分は、画面で起きていることを短く書く。
    - 要約、感想、前置き、結びの言葉、時刻表示、Markdown 記法は書かない。
    """

    let model: GeminiModel
    let apiKey: String?
    var session: URLSession = .gemini

    var isReady: Bool { apiKey != nil }

    func transcript(of page: URL) async throws -> Transcript {
        let request = try interactionRequest(page: page)
        do {
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw GeminiError.from(status: status, body: data) }
            guard let interaction = GeminiInteraction.decode(data) else { throw LLMError.decoding }
            let transcript = Transcript(pasted: try interaction.outputText())
            guard !transcript.isEmpty else { throw GeminiError.empty }
            return transcript
        } catch {
            throw GeminiError.wrap(error)
        }
    }

    /// Checks the key and the model without reading a video.
    func checkConnection() async throws {
        do {
            var request = try request(path: "models/\(model.rawValue)")
            request.timeoutInterval = 20
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw GeminiError.from(status: status, body: data) }
        } catch {
            throw GeminiError.wrap(error)
        }
    }

    private func request(path: String) throws -> URLRequest {
        guard let apiKey else { throw GeminiError.missingKey }
        var request = URLRequest(url: Self.baseURL.appending(path: path))
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        return request
    }

    func interactionRequest(page: URL) throws -> URLRequest {
        var request = try request(path: "interactions")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": model.rawValue,
            // Google keeps stored interactions for up to 55 days, so storing is turned off.
            "store": false,
            "input": [
                ["type": "text", "text": Self.prompt],
                ["type": "video", "uri": page.absoluteString],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
        return request
    }
}

extension URLSession {
    /// Writes nothing to disk. A long video can take minutes before the first byte arrives.
    static let gemini: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 900
        return URLSession(configuration: configuration)
    }()
}

/// The parts of an Interactions API reply that the app uses. Thought and tool steps are ignored.
struct GeminiInteraction: Decodable {
    struct Step: Decodable {
        struct Content: Decodable {
            let type: String?
            let text: String?
        }

        let type: String?
        let content: [Content]

        private enum CodingKeys: String, CodingKey { case type, content }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            type = try? container.decode(String.self, forKey: .type)
            content = (try? container.decode([Content].self, forKey: .content)) ?? []
        }
    }

    struct Fault: Decodable {
        let code: String?
        let message: String?

        /// The documentation describes `code` as a URI, so only its last part is compared.
        var shortCode: String? { code?.split(separator: "/").last.map(String.init) }
    }

    let status: String?
    let steps: [Step]?
    let errors: [Fault]?

    /// Google wraps some replies in an array of one, so both shapes are read.
    static func decode(_ data: Data) -> GeminiInteraction? {
        let decoder = JSONDecoder()
        return (try? decoder.decode(GeminiInteraction.self, from: data))
            ?? (try? decoder.decode([GeminiInteraction].self, from: data))?.first
    }

    var text: String {
        (steps ?? [])
            .filter { $0.type == "model_output" }
            .flatMap(\.content)
            .filter { $0.type == "text" }
            .compactMap(\.text)
            .joined()
    }

    /// The text of a finished reply. A cut-off or blocked reply is an error, so nothing is silently missing.
    func outputText() throws -> String {
        let text = text.trimmed
        if status == "completed", !text.isEmpty { return text }
        if let fault = errors?.first {
            throw GeminiError.from(code: fault.shortCode, status: 0, message: fault.message)
        }
        switch status {
        case "incomplete": throw GeminiError.tooLong
        case "completed": throw GeminiError.empty
        default: throw GeminiError.rejected(status ?? "応答なし")
        }
    }
}
