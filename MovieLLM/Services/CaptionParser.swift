import Foundation

enum CaptionParser {
    static func segments(fromXML data: Data) -> [String] {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.segments.compactMap(clean)
    }

    private static func clean(_ raw: String) -> String? {
        let text = unescape(raw)
            .replacingOccurrences(of: "\n", with: " ")
            .trimmed
        guard !text.isEmpty, !isSoundTag(text) else { return nil }
        return text
    }

    private static func isSoundTag(_ text: String) -> Bool {
        (text.hasPrefix("[") && text.hasSuffix("]")) || (text.hasPrefix("♪") && text.hasSuffix("♪"))
    }

    // InnerTube captions often double-escape entities (e.g. &amp;#39;)
    private static func unescape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        private(set) var segments: [String] = []
        private var buffer = ""
        private var depth = 0

        private func isSegmentElement(_ name: String) -> Bool {
            name == "p" || name == "text"
        }

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            if isSegmentElement(elementName) {
                depth += 1
                buffer = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if depth > 0 { buffer += string }
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            if isSegmentElement(elementName) {
                depth -= 1
                segments.append(buffer)
                buffer = ""
            }
        }
    }
}
