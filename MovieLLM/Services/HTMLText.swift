import Foundation

/// HTML から、読む価値のある本文の行だけを取り出す。ナビゲーションや広告などのノイズは、できるだけ捨てる。
enum HTMLText {
    struct Page: Equatable {
        var title: String?
        var lines: [String]
    }

    private static let noiseTags = [
        "head", "title", "script", "style", "noscript", "svg", "template", "iframe", "nav", "header", "footer", "aside", "button", "select",
    ]

    static func extract(from html: String) -> Page {
        var body = replace("<!--.*?-->", in: html, with: "")
        for tag in noiseTags {
            body = replace("<\(tag)\\b[^>]*>.*?</\(tag)\\s*>", in: body, with: "")
        }
        let focused = innerHTML(of: "main", in: body) ?? innerHTML(of: "article", in: body)
        let candidate = focused.map(lines(from:)) ?? []
        // 本文の入れ物（main / article）が見つかっても、短すぎるときは外れの可能性が高いので、全体を使う。
        let useful = candidate.joined().count >= 200 ? candidate : lines(from: body)
        return Page(title: title(in: html), lines: useful)
    }

    // MARK: - 部品

    static func title(in html: String) -> String? {
        let patterns = [
            #"<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']*)["']"#,
            #"<meta[^>]+content=["']([^"']*)["'][^>]+property=["']og:title["']"#,
            #"<title[^>]*>(.*?)</title>"#,
        ]
        for pattern in patterns {
            if let match = firstMatch(pattern, in: html) {
                let text = collapse(decodeEntities(match))
                if !text.isEmpty { return text }
            }
        }
        return nil
    }

    /// 指定したタグの中身を、同じタグが複数あれば連結して返す。なければ nil。
    private static func innerHTML(of tag: String, in html: String) -> String? {
        let matches = allMatches("<\(tag)\\b[^>]*>(.*?)</\(tag)\\s*>", in: html)
        return matches.isEmpty ? nil : matches.joined(separator: "\n")
    }

    static func lines(from html: String) -> [String] {
        var text = replace(#"</?(p|div|li|ul|ol|br|tr|td|th|h[1-6]|section|article|table|dd|dt|dl|blockquote|figcaption)\b[^>]*>"#,
                           in: html, with: "\n")
        text = replace("<[^>]+>", in: text, with: "")
        text = decodeEntities(text)

        var result: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = collapse(raw)
            if line.isEmpty || line == result.last { continue }
            result.append(line)
        }
        return result
    }

    /// 空白（全角・改行を含む）を1つの半角スペースにまとめ、前後を削る。
    static func collapse(_ text: String) -> String {
        replace(#"[\s\u{00A0}\u{3000}]+"#, in: text, with: " ").trimmed
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "hellip": "…",
        "ndash": "–", "mdash": "—", "middot": "·", "laquo": "«", "raquo": "»", "copy": "©",
    ]

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&"), let regex = try? NSRegularExpression(pattern: "&(#[xX]?[0-9A-Fa-f]+|[A-Za-z]+);") else {
            return text
        }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: last, length: match.range.location - last))
            let name = source.substring(with: match.range(at: 1))
            result += decode(entity: name) ?? source.substring(with: match.range)
            last = match.range.location + match.range.length
        }
        result += source.substring(from: last)
        return result
    }

    private static func decode(entity name: String) -> String? {
        if name.hasPrefix("#") {
            let digits = name.dropFirst()
            let value = digits.first == "x" || digits.first == "X"
                ? UInt32(digits.dropFirst(), radix: 16)
                : UInt32(digits)
            return value.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return namedEntities[name]
    }

    // MARK: - 正規表現

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = regex(pattern) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(
            in: text, range: range, withTemplate: NSRegularExpression.escapedTemplate(for: template)
        )
    }

    private static func allMatches(_ pattern: String, in text: String) -> [String] {
        guard let regex = regex(pattern) else { return [] }
        let source = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: source.length)).compactMap {
            $0.numberOfRanges > 1 ? source.substring(with: $0.range(at: 1)) : nil
        }
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        allMatches(pattern, in: text).first
    }
}
