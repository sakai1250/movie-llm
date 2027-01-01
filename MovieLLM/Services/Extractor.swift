import Foundation

enum ExtractionProgress: Equatable {
    case reading(current: Int, total: Int)
    case composing
}

enum ExtractionError: LocalizedError, Equatable {
    case emptyTranscript
    case nothingFound

    var errorDescription: String? {
        switch self {
        case .emptyTranscript:
            return "文章が空でした。"
        case .nothingFound:
            return "指示に合う情報が見つかりませんでした。指示を変えてお試しください。"
        }
    }
}

@MainActor
struct Extractor {
    private static let noneTrimSet = CharacterSet(charactersIn: "。.・- ")
    private static let maxSplitDepth = 2
    private static let maxMergePasses = 4

    let llm: LLMClient
    var systemPrompt: String
    var sectionPrompt: (String, String, Int, Int) -> String
    var composePrompt: (String, String) -> String
    var chunkCharacters: Int
    var noteCharacters: Int
    var sectionMaxTokens: Int
    var finalMaxTokens: Int

    init(
        llm: LLMClient,
        systemPrompt: String = Prompts.system,
        sectionPrompt: @escaping (String, String, Int, Int) -> String = Prompts.section(instruction:transcript:index:total:),
        composePrompt: @escaping (String, String) -> String = Prompts.compose(instruction:notes:)
    ) {
        self.llm = llm
        self.systemPrompt = systemPrompt
        self.sectionPrompt = sectionPrompt
        self.composePrompt = composePrompt
        let limits = llm.limits
        self.chunkCharacters = limits.chunkCharacters
        self.noteCharacters = limits.noteCharacters
        self.sectionMaxTokens = limits.sectionMaxTokens
        self.finalMaxTokens = limits.finalMaxTokens
    }

    /// Answers a question about a text that was already read.
    static func followUp(llm: LLMClient) -> Extractor {
        Extractor(
            llm: llm,
            systemPrompt: Prompts.followUpSystem,
            sectionPrompt: Prompts.followUpSection(instruction:transcript:index:total:),
            composePrompt: Prompts.single(instruction:transcript:)
        )
    }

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
            let prompt = Prompts.single(instruction: instruction, transcript: chunks[0])
            return try await streamFinal(prompt, onPartial: onPartial)
        }

        var notes: [String] = []
        for (offset, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            onProgress(.reading(current: offset + 1, total: chunks.count))
            let note = try await condense(chunk, depth: 0) { text in
                sectionPrompt(instruction, text, offset + 1, chunks.count)
            }
            if !Self.isNone(note) {
                notes.append(note)
            }
        }
        guard !notes.isEmpty else { throw ExtractionError.nothingFound }

        let mergedNotes = try await mergeUntilFits(notes, instruction: instruction)
        try Task.checkCancellation()
        onProgress(.composing)
        let prompt = composePrompt(instruction, mergedNotes.joined(separator: "\n"))
        return try await streamFinal(prompt, onPartial: onPartial)
    }

    private func condense(_ text: String, depth: Int, makePrompt: (String) -> String) async throws -> String {
        do {
            let reply = try await llm.respond(
                system: systemPrompt,
                prompt: makePrompt(text),
                maxTokens: sectionMaxTokens
            )
            return reply.trimmed
        } catch LLMError.contextTooLong where depth < Self.maxSplitDepth && text.count > 1 {
            var parts: [String] = []
            for half in Self.halves(of: text) {
                try Task.checkCancellation()
                let part = try await condense(half, depth: depth + 1, makePrompt: makePrompt)
                if !Self.isNone(part) {
                    parts.append(part)
                }
            }
            return parts.isEmpty ? "なし" : parts.joined(separator: "\n")
        }
    }

    private func mergeUntilFits(_ notes: [String], instruction: String) async throws -> [String] {
        var current = notes
        for _ in 0..<Self.maxMergePasses {
            if Self.totalLength(of: current) <= noteCharacters {
                return current
            }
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
                let reply = try await llm.respond(
                    system: systemPrompt,
                    prompt: prompt,
                    maxTokens: sectionMaxTokens
                )
                merged.append(reply.trimmed)
            }
            current = merged
        }
        return [String(current.joined(separator: "\n").prefix(noteCharacters))]
    }

    private func streamFinal(_ prompt: String, onPartial: (String) -> Void) async throws -> String {
        var latest = ""
        for try await snapshot in llm.stream(system: systemPrompt, prompt: prompt, maxTokens: finalMaxTokens) {
            latest = snapshot
            onPartial(snapshot)
        }
        try Task.checkCancellation()
        let result = latest.trimmed
        guard !result.isEmpty else { throw ExtractionError.nothingFound }
        return result
    }

    static func isNone(_ note: String) -> Bool {
        let text = note.trimmed.trimmingCharacters(in: noneTrimSet)
        return text.isEmpty || text == "なし"
    }

    private static func totalLength(of notes: [String]) -> Int {
        notes.reduce(0) { $0 + $1.count + 1 }
    }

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
        if !current.isEmpty {
            groups.append(current)
        }
        return groups
    }

    static func halves(of text: String) -> [String] {
        let middle = text.index(text.startIndex, offsetBy: text.count / 2)
        let breakIndex = text[middle...].firstIndex(of: "\n") ?? middle
        let cut = breakIndex == text.endIndex ? middle : breakIndex
        return [String(text[..<cut]), String(text[cut...]).trimmed].filter { !$0.isEmpty }
    }
}
