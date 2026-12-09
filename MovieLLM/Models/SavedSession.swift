import Foundation

struct SavedSession: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var updatedAt: Date
    var transcript: Transcript
    var messages: [ExtractViewModel.Message]

    var previewText: String {
        let raw = messages.last(where: { $0.role == .assistant })?.text
            ?? messages.last?.text
            ?? ""
        let singleLine = raw
            .components(separatedBy: .newlines)
            .map(\.trimmed)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return Self.truncate(singleLine, limit: 80)
    }

    static func makeTitle(
        transcript: Transcript,
        fileName: String?,
        urlText: String
    ) -> String {
        if let title = transcript.title?.trimmed, !title.isEmpty {
            return truncate(title, limit: 60)
        }
        if let fileName = fileName?.trimmed, !fileName.isEmpty {
            return truncate(fileName, limit: 60)
        }
        let trimmedURL = urlText.trimmed
        if !trimmedURL.isEmpty {
            return truncate(trimmedURL, limit: 60)
        }
        if let firstLine = transcript.segments.first?.trimmed, !firstLine.isEmpty {
            return truncate(firstLine, limit: 40)
        }
        return "抽出メモ"
    }

    private static func truncate(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "…"
    }
}
