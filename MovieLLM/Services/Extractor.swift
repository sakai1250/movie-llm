import Foundation

enum ExtractionProgress: Equatable {
    /// 長い字幕を区間に分けて読んでいる
    case reading(current: Int, total: Int)
    /// 結果を整えて書いている
    case composing
}

enum ExtractionError: LocalizedError, Equatable {
    case emptyTranscript
    case nothingFound

    var errorDescription: String? {
        switch self {
        case .emptyTranscript: return "字幕が空でした。"
        case .nothingFound: return "指示に合う情報が、この動画の字幕から見つかりませんでした。指示を変えてお試しください。"
        }
    }
}

/// 字幕から、指示に合う情報だけを取り出す。
///
/// 端末内モデルの文脈は短いので、長い字幕は区間に分けて「関係する情報のメモ」にし（map）、
/// メモを1つにまとめて最終の形に整える（reduce）。短い字幕は1回で済ませる。
@MainActor
struct Extractor {
    let llm: LocalLLM
    /// 字幕1区間の最大文字数
    var chunkCharacters = 1100
    /// 最終の整形に渡すメモの最大文字数
    var noteCharacters = 1600
    var sectionMaxTokens = 500
    var finalMaxTokens = 900

    /// - Parameters:
    ///   - onProgress: 処理の段階が変わるたびに呼ぶ
    ///   - onPartial: 結果が生成されるたびに、ここまでの全文で呼ぶ
    func extract(
        from transcript: Transcript,
        instruction: String,
        onProgress: (ExtractionProgress) -> Void,
        onPartial: (String) -> Void
    ) async throws -> String {
        let chunks = TranscriptChunker.chunks(from: transcript.segments, maxCharacters: chunkCharacters)
        guard !chunks.isEmpty else { throw ExtractionError.emptyTranscript }

        if chunks.count == 1 {
            onProgress(.composing)
            return try await streamFinal(
                Prompts.single(instruction: instruction, transcript: chunks[0]), onPartial: onPartial
            )
        }

        var notes: [String] = []
        for (offset, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            onProgress(.reading(current: offset + 1, total: chunks.count))
            let prompt = { (text: String) in
                Prompts.section(instruction: instruction, transcript: text, index: offset + 1, total: chunks.count)
            }
            let note = try await condense(chunk, prompt: prompt, depth: 0)
            if !Self.isNone(note) { notes.append(note) }
        }
        guard !notes.isEmpty else { throw ExtractionError.nothingFound }

        notes = try await mergeUntilFits(notes, instruction: instruction)
        try Task.checkCancellation()
        onProgress(.composing)
        let prompt = Prompts.compose(instruction: instruction, notes: notes.joined(separator: "\n"))
        return try await streamFinal(prompt, onPartial: onPartial)
    }

    // MARK: - map

    /// 1区間をメモにする。文脈をあふれたら、区間を半分に割って再挑戦する。
    private func condense(_ text: String, prompt: (String) -> String, depth: Int) async throws -> String {
        do {
            let reply = try await llm.respond(system: Prompts.system, prompt: prompt(text), maxTokens: sectionMaxTokens)
            return reply.trimmed
        } catch LLMError.contextTooLong where depth < 2 && text.count > 1 {
            let halves = Self.halves(of: text)
            var parts: [String] = []
            for half in halves {
                try Task.checkCancellation()
                let part = try await condense(half, prompt: prompt, depth: depth + 1)
                if !Self.isNone(part) { parts.append(part) }
            }
            return parts.isEmpty ? "なし" : parts.joined(separator: "\n")
        }
    }

    // MARK: - reduce

    /// メモの合計が長すぎるあいだ、メモをまとめ直して短くする。
    private func mergeUntilFits(_ notes: [String], instruction: String) async throws -> [String] {
        var current = notes
        for _ in 0..<4 {
            if Self.length(of: current) <= noteCharacters { return current }
            let groups = Self.group(current, limit: noteCharacters)
            guard groups.count < current.count else { break }
            var merged: [String] = []
            for group in groups {
                try Task.checkCancellation()
                if group.count == 1 {
                    merged.append(group[0])
                    continue
                }
                let prompt = Prompts.merge(instruction: instruction, notes: group.joined(separator: "\n"))
                let reply = try await llm.respond(system: Prompts.system, prompt: prompt, maxTokens: sectionMaxTokens)
                merged.append(reply.trimmed)
            }
            current = merged
        }
        // まとめきれなければ、最後に入るぶんだけ残す。
        return [String(current.joined(separator: "\n").prefix(noteCharacters))]
    }

    // MARK: - 最終

    private func streamFinal(_ prompt: String, onPartial: (String) -> Void) async throws -> String {
        var latest = ""
        let stream = llm.stream(system: Prompts.system, prompt: prompt, maxTokens: finalMaxTokens)
        for try await snapshot in stream {
            latest = snapshot
            onPartial(snapshot)
        }
        try Task.checkCancellation()
        let result = latest.trimmed
        guard !result.isEmpty else { throw ExtractionError.nothingFound }
        return result
    }

    // MARK: - 部品

    /// 「なし」だけの返答は、関係する情報がなかったという意味。
    static func isNone(_ note: String) -> Bool {
        let text = note.trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "。.・- "))
        return text.isEmpty || text == "なし"
    }

    private static func length(of notes: [String]) -> Int {
        notes.reduce(0) { $0 + $1.count + 1 }
    }

    /// メモを順番のまま、1グループが `limit` 文字に収まるように分ける。
    static func group(_ notes: [String], limit: Int) -> [[String]] {
        var groups: [[String]] = []
        var current: [String] = []
        var size = 0
        for note in notes {
            if !current.isEmpty, size + note.count + 1 > limit {
                groups.append(current)
                current = []
                size = 0
            }
            current.append(note)
            size += note.count + 1
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }

    /// 改行の近くで2つに割る。改行がなければ真ん中で割る。
    static func halves(of text: String) -> [String] {
        let middle = text.index(text.startIndex, offsetBy: text.count / 2)
        let breakIndex = text[middle...].firstIndex(of: "\n") ?? middle
        let cut = breakIndex == text.endIndex ? middle : breakIndex
        return [String(text[..<cut]), String(text[cut...]).trimmed].filter { !$0.isEmpty }
    }
}
