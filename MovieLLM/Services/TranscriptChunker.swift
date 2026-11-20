import Foundation

/// 端末内モデルは文脈が約4,000トークンと短いので、長い字幕を一定の文字数ごとに分ける。
enum TranscriptChunker {
    /// 字幕を行の切れ目で詰めていき、1つが `maxCharacters` を超えないようにまとめる。
    /// 1行だけで上限を超える場合は、句点などの近くで切る。
    static func chunks(from segments: [String], maxCharacters: Int) -> [String] {
        precondition(maxCharacters > 0)
        var result: [String] = []
        var current = ""

        func flush() {
            if !current.isEmpty { result.append(current) }
            current = ""
        }

        for segment in segments.flatMap({ split($0, maxCharacters: maxCharacters) }) {
            let added = current.isEmpty ? segment.count : segment.count + 1
            if current.count + added > maxCharacters { flush() }
            current += current.isEmpty ? segment : "\n" + segment
        }
        flush()
        return result
    }

    /// 上限を超える1行を、後半にある句点・感嘆符の直後で優先して切る。見つからなければ文字数で切る。
    static func split(_ text: String, maxCharacters: Int) -> [String] {
        guard text.count > maxCharacters else { return [text] }
        let breakers: Set<Character> = ["。", "！", "？", ".", "!", "?", "、"]
        var pieces: [String] = []
        var rest = Substring(text)

        while rest.count > maxCharacters {
            let window = rest.prefix(maxCharacters)
            let cut: Substring.Index
            if let index = window.lastIndex(where: { breakers.contains($0) }),
               window.distance(from: window.startIndex, to: index) >= maxCharacters / 2 {
                cut = window.index(after: index)
            } else {
                cut = window.endIndex
            }
            pieces.append(String(rest[..<cut]))
            rest = rest[cut...]
        }
        if !rest.isEmpty { pieces.append(String(rest)) }
        return pieces
    }
}
