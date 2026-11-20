import Foundation

protocol WebPageFetching {
    func page(url: URL) async throws -> Transcript
}

/// Web ページの本文を取り出す。ページを読み込んだあとに JavaScript で表示される内容や、ログインが必要なページは読み取れない。
struct WebPageService: WebPageFetching {
    var session: URLSession = .shared
    /// 本文の最大文字数。長すぎるページは、読み切れないので先頭から使う。
    var maxCharacters = 30_000

    func page(url: URL) async throws -> Transcript {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        request.setValue("ja,en;q=0.8", forHTTPHeaderField: "Accept-Language")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SourceError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw SourceError.malformed }
        guard (200..<300).contains(http.statusCode) else { throw SourceError.network("HTTP \(http.statusCode)") }

        let contentType = http.value(forHTTPHeaderField: "Content-Type")
        if let contentType, !contentType.lowercased().contains("html"), !contentType.lowercased().hasPrefix("text/") {
            throw SourceError.notHTML
        }

        let page = HTMLText.extract(from: HTMLDecoder.string(from: data, contentType: contentType))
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

/// ページの文字コードを、HTTP ヘッダーと `<meta>` から判断して文字列にする。日本語の古いサイトの Shift_JIS・EUC-JP にも対応する。
enum HTMLDecoder {
    static func string(from data: Data, contentType: String?) -> String {
        var candidates: [String.Encoding] = []
        if let name = charset(inHeader: contentType) ?? charset(inMeta: data), let encoding = encoding(named: name) {
            candidates.append(encoding)
        }
        candidates += [.utf8, .shiftJIS, .japaneseEUC, .iso2022JP]
        for encoding in candidates {
            if let text = String(data: data, encoding: encoding) { return text }
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func charset(inHeader contentType: String?) -> String? {
        guard let contentType else { return nil }
        return capture(#"charset=["']?([\w-]+)"#, in: contentType)
    }

    static func charset(inMeta data: Data) -> String? {
        let head = String(decoding: data.prefix(2048), as: UTF8.self)
        return capture(#"charset=["']?([\w-]+)"#, in: head)
    }

    private static func capture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              match.numberOfRanges > 1
        else { return nil }
        return (text as NSString).substring(with: match.range(at: 1))
    }

    private static func encoding(named name: String) -> String.Encoding? {
        let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard cf != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }
}
