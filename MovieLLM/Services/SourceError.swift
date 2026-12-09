import Foundation

enum SourceError: LocalizedError, Equatable {
    case unplayable(String)
    case noCaptions
    case network(String)
    case malformed
    case notHTML
    case emptyPage
    case unsupportedFile
    case noAudio
    case noSpeech
    case speechUnavailable
    case speechLanguageUnsupported
    case speechFailed(String)

    var errorDescription: String? {
        switch self {
        case let .unplayable(reason):
            return "この動画の情報を取得できませんでした（\(reason)）。"
        case .noCaptions:
            return "この動画には字幕がありません。テキストを貼り付けるか、動画ファイルを選んでください。"
        case let .network(message):
            return "取得に失敗しました（\(message)）。通信環境を確認するか、テキストを貼り付けてください。"
        case .malformed:
            return "データの形式を読み取れませんでした。テキストを貼り付けてください。"
        case .notHTML:
            return "Web ページではない URL です。ページまたは動画の URL を入力してください。"
        case .emptyPage:
            return "ページから本文を読み取れませんでした。ログインが必要なページや動的に読み込まれるページには対応していません。テキストを貼り付けてください。"
        case .unsupportedFile:
            return "このファイルは読み込めませんでした。動画または音声ファイルを選んでください。"
        case .noAudio:
            return "このファイルには音声が含まれていません。"
        case .noSpeech:
            return "音声から話し言葉を読み取れませんでした。"
        case .speechUnavailable:
            return "この端末では音声認識を利用できません。"
        case .speechLanguageUnsupported:
            return "この端末の言語設定では音声認識を利用できません。"
        case let .speechFailed(message):
            return "音声の文字起こしに失敗しました（\(message)）。"
        }
    }
}

extension URLSession {
    func httpData(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await self.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SourceError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw SourceError.malformed
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SourceError.network("HTTP \(http.statusCode)")
        }
        return (data, http)
    }
}
