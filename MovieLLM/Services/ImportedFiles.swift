import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum ImportedFiles {
    static let allowedTypes: [UTType] = [.movie, .audio]
    private static let folderPrefix = "imports-"

    static func copy(from source: URL) throws -> URL {
        let folderName = folderPrefix + UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(folderName)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }

    static func importSecurityScoped(_ url: URL) throws -> URL {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        return try copy(from: url)
    }

    static func remove(_ copy: URL) {
        let folder = copy.deletingLastPathComponent().standardizedFileURL
        let temp = FileManager.default.temporaryDirectory.standardizedFileURL
        let name = folder.lastPathComponent
        guard folder.deletingLastPathComponent().path == temp.path,
              name.hasPrefix(folderPrefix),
              UUID(uuidString: String(name.dropFirst(folderPrefix.count))) != nil
        else { return }
        try? FileManager.default.removeItem(at: folder)
    }
}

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
