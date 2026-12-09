import Foundation

struct Transcript: Codable, Equatable, Sendable {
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

    init(pasted text: String) {
        let lines = text
            .components(separatedBy: .newlines)
            .map(\.trimmed)
            .filter { !$0.isEmpty }
        self.init(segments: lines)
    }
}

enum YouTubeURL {
    private static let pathPrefixes: Set<String> = ["shorts", "embed", "live", "v"]

    static func videoID(from input: String) -> String? {
        let text = input.trimmed
        if isValidID(text) { return text }

        guard let components = urlComponents(from: text),
              let host = components.host?.lowercased()
        else { return nil }

        let pathParts = components.path.split(separator: "/").map(String.init)

        if host == "youtu.be" {
            return pathParts.first.flatMap(validID)
        }
        guard host == "youtube.com" || host.hasSuffix(".youtube.com") else {
            return nil
        }

        if let value = components.queryItems?.first(where: { $0.name == "v" })?.value,
           let id = validID(value) {
            return id
        }
        if pathParts.count >= 2, pathPrefixes.contains(pathParts[0]) {
            return validID(pathParts[1])
        }
        return nil
    }

    private static func validID(_ value: String) -> String? {
        isValidID(value) ? value : nil
    }

    private static func isValidID(_ value: String) -> Bool {
        value.count == 11 && value.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_")
        }
    }
}

enum WebURL {
    static func url(from input: String) -> URL? {
        let text = input.trimmed
        guard !text.isEmpty, !text.contains(where: \.isWhitespace),
              let components = urlComponents(from: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              host.contains("."),
              !host.hasSuffix(".")
        else { return nil }
        return components.url
    }
}

private func urlComponents(from raw: String) -> URLComponents? {
    let withScheme = raw.contains("://") ? raw : "https://" + raw
    return URLComponents(string: withScheme)
}
