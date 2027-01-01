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
        self.init(segments: Self.removingTimestamps(from: lines))
    }

    private static let clockPattern = #"^(\d{1,2}:)?\d{1,2}:\d{2}"#
    private static let minimumTimestamps = 3

    // A copied video transcript has a time on its own line or at the start of
    // each line. Only times that begin within the first minute and never go back
    // are removed, so that schedules and ratios keep their numbers.
    private static func removingTimestamps(from lines: [String]) -> [String] {
        let ownLine = clockPattern + "$"
        let ownLineCount = lines.filter { $0.range(of: ownLine, options: .regularExpression) != nil }.count
        let marker = ownLineCount >= minimumTimestamps ? ownLine : clockPattern + #"\s+"#

        let times = lines.compactMap { line in
            line.range(of: marker, options: .regularExpression).map { seconds(in: String(line[$0])) }
        }
        guard times.count >= minimumTimestamps, times[0] < 60, times == times.sorted() else { return lines }

        return lines.compactMap { line in
            guard let match = line.range(of: marker, options: .regularExpression) else { return line }
            let rest = String(line[match.upperBound...])
            return rest.isEmpty ? nil : rest
        }
    }

    private static func seconds(in clock: String) -> Int {
        clock.trimmed.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }
}

/// Recognizes YouTube addresses so the app can send the user to YouTube.
/// The app itself never requests anything from these addresses.
enum YouTubeURL {
    private static let pathPrefixes: Set<String> = ["shorts", "embed", "live", "v"]

    /// The page to open in YouTube when the input points at YouTube, otherwise nil.
    static func page(from input: String) -> URL? {
        guard let url = WebURL.url(from: input), isYouTube(url) else { return nil }
        guard let id = videoID(from: input) else { return url }
        return URL(string: "https://www.youtube.com/watch?v=\(id)")
    }

    static func isYouTube(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return ["youtube.com", "youtu.be", "youtube-nocookie.com", "youtube.googleapis.com"].contains { domain in
            host == domain || host.hasSuffix("." + domain)
        }
    }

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
