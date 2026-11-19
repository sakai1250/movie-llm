import Foundation

struct WatchlistItem: Codable, Identifiable, Equatable {
    var movie: MovieRecommendation
    var addedAt: Date
    var watched: Bool

    var id: String { movie.id }
}

/// 「観たい／観た」の一覧。端末内の JSON ファイルに保存する（サーバーには送らない）。
@MainActor
final class WatchlistStore: ObservableObject {
    @Published private(set) var items: [WatchlistItem] = []

    private let fileURL: URL

    init(fileURL: URL = WatchlistStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    nonisolated static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("watchlist.json")
    }

    var toWatch: [WatchlistItem] { items.filter { !$0.watched } }
    var watched: [WatchlistItem] { items.filter(\.watched) }

    func contains(_ movie: MovieRecommendation) -> Bool {
        items.contains { $0.id == movie.id }
    }

    /// ウォッチリストにあれば外し、なければ「観たい」に追加する。
    func toggle(_ movie: MovieRecommendation) {
        if contains(movie) {
            remove(id: movie.id)
        } else {
            items.insert(WatchlistItem(movie: movie, addedAt: Date(), watched: false), at: 0)
            save()
        }
    }

    func remove(id: String) {
        items.removeAll { $0.id == id }
        save()
    }

    func toggleWatched(id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].watched.toggle()
        save()
    }

    // MARK: - 永続化

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        items = (try? decoder.decode([WatchlistItem].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoder.encode(items).write(to: fileURL, options: .atomic)
        } catch {
            // 保存に失敗してもアプリは動かし続ける（メモリ上の一覧は残る）。
            print("ウォッチリストの保存に失敗: \(error)")
        }
    }
}
