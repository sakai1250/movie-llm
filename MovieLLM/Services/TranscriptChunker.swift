import Foundation

enum TranscriptChunker {
    private static let sentenceBreakers: Set<Character> = ["。", "！", "？", ".", "!", "?", "、"]

    static func chunks(from segments: [String], maxCharacters: Int) -> [String] {
        precondition(maxCharacters > 0)
        var result: [String] = []
        var current = ""

        func flush() {
            if !current.isEmpty {
                result.append(current)
                current = ""
            }
        }

        for segment in segments.flatMap({ split($0, maxCharacters: maxCharacters) }) {
            let added = current.isEmpty ? segment.count : segment.count + 1
            if current.count + added > maxCharacters {
                flush()
            }
            current += current.isEmpty ? segment : "\n" + segment
        }
        flush()
        return result
    }

    static func split(_ text: String, maxCharacters: Int) -> [String] {
        guard text.count > maxCharacters else { return [text] }
        var pieces: [String] = []
        var rest = Substring(text)

        while rest.count > maxCharacters {
            let window = rest.prefix(maxCharacters)
            let cut: Substring.Index
            if let index = window.lastIndex(where: { sentenceBreakers.contains($0) }),
               window.distance(from: window.startIndex, to: index) >= maxCharacters / 2 {
                cut = window.index(after: index)
            } else {
                cut = window.endIndex
            }
            pieces.append(String(rest[..<cut]))
            rest = rest[cut...]
        }
        if !rest.isEmpty {
            pieces.append(String(rest))
        }
        return pieces
    }
}
