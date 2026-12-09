import Foundation

enum HTMLText {
    struct Page: Equatable {
        var title: String?
        var lines: [String]
    }

    private static let minimumFocusedLength = 200

    private static let commentRegex = makeRegex("<!--.*?-->")
    private static let noiseRegexes: [NSRegularExpression] = [
        "head", "title", "script", "style", "noscript", "svg", "template",
        "iframe", "nav", "header", "footer", "aside", "button", "select",
    ].map { makeRegex("<\($0)\\b[^>]*>.*?</\($0)\\s*>") }

    private static let titleRegexes: [NSRegularExpression] = [
        makeRegex(#"<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']*)["']"#),
        makeRegex(#"<meta[^>]+content=["']([^"']*)["'][^>]+property=["']og:title["']"#),
        makeRegex(#"<title[^>]*>(.*?)</title>"#),
    ]

    private static let mainRegex = makeRegex("<main\\b[^>]*>(.*?)</main\\s*>")
    private static let articleRegex = makeRegex("<article\\b[^>]*>(.*?)</article\\s*>")
    private static let blockTagRegex = makeRegex(
        #"</?(p|div|li|ul|ol|br|tr|td|th|h[1-6]|section|article|table|dd|dt|dl|blockquote|figcaption)\b[^>]*>"#
    )
    private static let anyTagRegex = makeRegex("<[^>]+>")
    private static let whitespaceRegex = makeRegex("[\\s\u{00A0}\u{3000}]+")
    private static let entityRegex = try! NSRegularExpression(pattern: "&(#[xX]?[0-9A-Fa-f]+|[A-Za-z]+);")

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "hellip": "…", "ndash": "–", "mdash": "—", "middot": "·",
        "laquo": "«", "raquo": "»", "copy": "©",
    ]

    static func extract(from html: String) -> Page {
        var body = replace(commentRegex, in: html, with: "")
        for regex in noiseRegexes {
            body = replace(regex, in: body, with: "")
        }

        let focused = innerHTML(matching: mainRegex, in: body) ?? innerHTML(matching: articleRegex, in: body)
        let candidate = focused.map(lines(from:)) ?? []
        let contentLines = candidate.joined().count >= minimumFocusedLength ? candidate : lines(from: body)
        return Page(title: title(in: html), lines: contentLines)
    }

    static func title(in html: String) -> String? {
        for regex in titleRegexes {
            if let match = allMatches(regex, in: html).first {
                let text = collapse(decodeEntities(match))
                if !text.isEmpty { return text }
            }
        }
        return nil
    }

    static func lines(from html: String) -> [String] {
        var text = replace(blockTagRegex, in: html, with: "\n")
        text = replace(anyTagRegex, in: text, with: "")
        text = decodeEntities(text)

        var result: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = collapse(raw)
            if line.isEmpty || line == result.last { continue }
            result.append(line)
        }
        return result
    }

    static func collapse(_ text: String) -> String {
        replace(whitespaceRegex, in: text, with: " ").trimmed
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in entityRegex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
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
            let value = (digits.first == "x" || digits.first == "X")
                ? UInt32(digits.dropFirst(), radix: 16)
                : UInt32(digits)
            return value.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return namedEntities[name]
    }

    private static func innerHTML(matching regex: NSRegularExpression, in html: String) -> String? {
        let matches = allMatches(regex, in: html)
        return matches.isEmpty ? nil : matches.joined(separator: "\n")
    }

    private static func makeRegex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
    }

    private static func replace(_ regex: NSRegularExpression, in text: String, with template: String) -> String {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(
            in: text,
            range: range,
            withTemplate: NSRegularExpression.escapedTemplate(for: template)
        )
    }

    private static func allMatches(_ regex: NSRegularExpression, in text: String) -> [String] {
        let source = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: source.length)).compactMap {
            $0.numberOfRanges > 1 ? source.substring(with: $0.range(at: 1)) : nil
        }
    }
}
