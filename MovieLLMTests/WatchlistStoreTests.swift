import XCTest
@testable import MovieLLM

@MainActor
final class WatchlistStoreTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL { directory.appendingPathComponent("watchlist.json") }

    private let inception = MovieRecommendation(
        title: "インセプション", originalTitle: "Inception", year: 2010,
        director: "クリストファー・ノーラン", genres: ["SF"], runtimeMinutes: 148, reason: "夢の中の夢。"
    )
    private let parasite = MovieRecommendation(
        title: "パラサイト 半地下の家族", originalTitle: "Parasite", year: 2019,
        director: "ポン・ジュノ", genres: ["ドラマ"], runtimeMinutes: 132, reason: "格差を描く傑作。"
    )

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WatchlistStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testToggleAddsAndRemoves() {
        let store = WatchlistStore(fileURL: fileURL)
        XCTAssertFalse(store.contains(inception))

        store.toggle(inception)
        XCTAssertTrue(store.contains(inception))
        XCTAssertEqual(store.toWatch.map(\.movie.title), ["インセプション"])

        store.toggle(inception)
        XCTAssertFalse(store.contains(inception))
        XCTAssertTrue(store.items.isEmpty)
    }

    func testNewestItemComesFirst() {
        let store = WatchlistStore(fileURL: fileURL)
        store.toggle(inception)
        store.toggle(parasite)
        XCTAssertEqual(store.items.map(\.movie.originalTitle), ["Parasite", "Inception"])
    }

    func testToggleWatchedMovesBetweenSections() {
        let store = WatchlistStore(fileURL: fileURL)
        store.toggle(inception)
        store.toggleWatched(id: inception.id)
        XCTAssertTrue(store.toWatch.isEmpty)
        XCTAssertEqual(store.watched.count, 1)

        store.toggleWatched(id: inception.id)
        XCTAssertEqual(store.toWatch.count, 1)
        XCTAssertTrue(store.watched.isEmpty)
    }

    func testPersistsAcrossInstances() {
        let first = WatchlistStore(fileURL: fileURL)
        first.toggle(inception)
        first.toggle(parasite)
        first.toggleWatched(id: parasite.id)

        let second = WatchlistStore(fileURL: fileURL)
        XCTAssertEqual(second.items.count, 2)
        XCTAssertEqual(second.watched.map(\.movie.originalTitle), ["Parasite"])
        XCTAssertEqual(second.toWatch.map(\.movie.originalTitle), ["Inception"])
    }

    func testCorruptFileIsIgnored() throws {
        try Data("not json".utf8).write(to: fileURL)
        let store = WatchlistStore(fileURL: fileURL)
        XCTAssertTrue(store.items.isEmpty)
    }
}
