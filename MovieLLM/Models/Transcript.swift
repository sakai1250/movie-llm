import Foundation

/// 動画の字幕。1行が字幕1つ分（貼り付けの場合は1行）。
struct Transcript: Equatable, Sendable {
    var title: String?
    var languageCode: String?
    var segments: [String]

    var text: String { segments.joined(separator: "\n") }
    var isEmpty: Bool { segments.isEmpty }

    init(title: String? = nil, languageCode: String? = nil, segments: [String]) {
        self.title = title
        self.languageCode = languageCode
        self.segments = segments
    }

    /// ユーザーが貼り付けた字幕テキストから作る。空行は捨てる。
    init(pasted text: String) {
        self.init(segments: text.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty })
    }
}

/// YouTube の URL（または動画 ID）から動画 ID を取り出す。
enum YouTubeURL {
    static func videoID(from input: String) -> String? {
        let text = input.trimmed
        if isValidID(text) { return text }

        let withScheme = text.contains("://") ? text : "https://" + text
        guard let components = URLComponents(string: withScheme),
              let host = components.host?.lowercased()
        else { return nil }

        let pathParts = components.path.split(separator: "/").map(String.init)

        if host == "youtu.be" {
            return pathParts.first.flatMap(validID)
        }
        guard host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }

        if let value = components.queryItems?.first(where: { $0.name == "v" })?.value, let id = validID(value) {
            return id
        }
        // /shorts/ID, /embed/ID, /live/ID, /v/ID
        if pathParts.count >= 2, ["shorts", "embed", "live", "v"].contains(pathParts[0]) {
            return validID(pathParts[1])
        }
        return nil
    }

    private static func validID(_ value: String) -> String? { isValidID(value) ? value : nil }

    private static func isValidID(_ value: String) -> Bool {
        value.count == 11 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}

/// YouTube 以外の、Web ページとして読む URL。
enum WebURL {
    /// http(s) の URL を返す。「example.com/recipe」のようにスキームがなくても、ドメインらしければ補う。
    static func url(from input: String) -> URL? {
        let text = input.trimmed
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let withScheme = text.contains("://") ? text : "https://" + text
        guard let components = URLComponents(string: withScheme),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, host.contains("."), !host.hasSuffix(".")
        else { return nil }
        return components.url
    }
}
