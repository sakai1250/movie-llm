import Foundation

protocol WebPageFetching {
    func page(url: URL) async throws -> Transcript
}

struct WebPageService: WebPageFetching {
    var session: URLSession = .shared
    var maxCharacters = 30_000

    func page(url: URL) async throws -> Transcript {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        request.setValue("ja,en;q=0.8", forHTTPHeaderField: "Accept-Language")

        let blocker = YouTubeRedirectBlocker()
        let data: Data
        let http: HTTPURLResponse
        do {
            (data, http) = try await session.httpData(for: request, delegate: blocker)
        } catch {
            if blocker.didBlock { throw SourceError.youtubeLink }
            throw error
        }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")
        if let lower = contentType?.lowercased(), !lower.contains("html"), !lower.hasPrefix("text/") {
            throw SourceError.notHTML
        }

        let decoded = HTMLDecoder.string(from: data, contentType: contentType)
        let page = HTMLText.extract(from: decoded)
        let lines = Self.clip(page.lines, to: maxCharacters)
        guard !lines.isEmpty else { throw SourceError.emptyPage }
        return Transcript(title: page.title, languageCode: nil, segments: lines)
    }

    static func clip(_ lines: [String], to limit: Int) -> [String] {
        var total = 0
        var result: [String] = []
        for line in lines {
            if total + line.count > limit { break }
            result.append(line)
            total += line.count + 1
        }
        return result
    }
}

/// Stops a short link or other redirect from leading the app to a YouTube page.
final class YouTubeRedirectBlocker: NSObject, URLSessionTaskDelegate {
    private(set) var didBlock = false

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        if let url = request.url, YouTubeURL.isYouTube(url) {
            didBlock = true
            completionHandler(nil)
        } else {
            completionHandler(request)
        }
    }
}

enum HTMLDecoder {
    private static let charsetRegex = try! NSRegularExpression(
        pattern: #"charset=["']?([\w-]+)"#,
        options: .caseInsensitive
    )

    static func string(from data: Data, contentType: String?) -> String {
        var candidates: [String.Encoding] = []
        if let name = charset(inHeader: contentType) ?? charset(inMeta: data),
           let encoding = encoding(named: name) {
            candidates.append(encoding)
        }
        candidates += [.utf8, .shiftJIS, .japaneseEUC, .iso2022JP]
        for encoding in candidates {
            if let text = String(data: data, encoding: encoding) {
                return text
            }
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func charset(inHeader contentType: String?) -> String? {
        guard let contentType else { return nil }
        return captureCharset(in: contentType)
    }

    static func charset(inMeta data: Data) -> String? {
        let head = String(decoding: data.prefix(2048), as: UTF8.self)
        return captureCharset(in: head)
    }

    private static func captureCharset(in text: String) -> String? {
        let nsText = text as NSString
        guard let match = charsetRegex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)),
              match.numberOfRanges > 1
        else { return nil }
        return nsText.substring(with: match.range(at: 1))
    }

    private static func encoding(named name: String) -> String.Encoding? {
        let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard cf != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }
}
