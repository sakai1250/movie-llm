import Foundation

/// 字幕・Web ページ・音声ファイルなど、抽出の元になる文章を用意できなかった理由。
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
            return "この動画には字幕がありません。字幕のテキストを自分で貼り付けるか、動画ファイルを選んでください。"
        case let .network(message):
            return "取得に失敗しました（\(message)）。通信を確認するか、テキストを貼り付けてください。"
        case .malformed:
            return "データの形式を読み取れませんでした。テキストを貼り付けてください。"
        case .notHTML:
            return "Web ページではない URL です。ページの URL か、動画の URL を入れてください。"
        case .emptyPage:
            return "ページから本文を読み取れませんでした。ログインが必要なページや、読み込みのあとに表示されるページは読み取れません。テキストを貼り付けてください。"
        case .unsupportedFile:
            return "このファイルは読み込めませんでした。動画か音声のファイルを選んでください。"
        case .noAudio:
            return "このファイルには音声が入っていません。"
        case .noSpeech:
            return "音声から話し言葉を読み取れませんでした。"
        case .speechUnavailable:
            return "この端末では、音声認識を利用できません。"
        case .speechLanguageUnsupported:
            return "音声認識が、この端末の言語に対応していません。"
        case let .speechFailed(message):
            return "音声の文字起こしに失敗しました（\(message)）。"
        }
    }
}
