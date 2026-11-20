import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// ユーザーが選んだ動画・音声ファイルを、アプリの一時フォルダーに写して扱う。
/// 選んだ元のファイルには手を加えず、使い終わった写しだけを消す。
enum ImportedFiles {
    static let allowedTypes: [UTType] = [.movie, .audio]

    /// 写しの置き場所を作って、そこへコピーする。
    static func copy(from source: URL) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("imports-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    /// ファイル App などから `fileImporter` で選んだ URL を取り込む。
    static func importSecurityScoped(_ url: URL) throws -> URL {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return try copy(from: url)
    }

    static func remove(_ copy: URL) {
        try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
    }
}

/// 写真ライブラリから選んだ動画。
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            PickedMovie(url: try ImportedFiles.copy(from: received.file))
        }
    }
}
