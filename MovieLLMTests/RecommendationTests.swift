import XCTest
@testable import MovieLLM

final class RecommendationTests: XCTestCase {
    func testDeduplicatedRemovesRepeatsAndEmptyTitles() {
        let response = RecommendationResponse(
            summary: "s",
            recommendations: [
                makeMovie(),
                makeMovie(title: "インセプション（重複）", originalTitle: "INCEPTION"),
                makeMovie(title: "  ", originalTitle: "Empty", year: 2000),
                makeMovie(title: "パラサイト", originalTitle: "Parasite", year: 2019),
            ]
        )
        let result = response.deduplicated()
        XCTAssertEqual(result.recommendations.map(\.title), ["インセプション", "パラサイト"])
        XCTAssertEqual(result.summary, "s")
    }

    func testMetaLineSkipsUnknownParts() {
        let movie = MovieRecommendation(
            title: "T", originalTitle: "T", year: 2000, director: "", genres: [], runtimeMinutes: 0, reason: "r"
        )
        XCTAssertEqual(movie.metaLine, "2000年")
        XCTAssertEqual(makeMovie().metaLine, "2010年 · クリストファー・ノーラン · 148分")
    }

    func testIdIsStableAndCaseInsensitive() {
        XCTAssertEqual(
            makeMovie(title: "A", originalTitle: "Inception").id,
            makeMovie(title: "B", originalTitle: "INCEPTION").id
        )
    }

    func testIdFallsBackToTitleWhenOriginalTitleIsEmpty() {
        XCTAssertEqual(makeMovie(title: "千と千尋の神隠し", originalTitle: " ", year: 2001).id, "千と千尋の神隠し#2001")
    }

    func testDiscoverPromptIncludesConditions() {
        let prompt = Prompts.discoverUserPrompt(
            mood: "笑いたい",
            genres: ["SF", "コメディ"],
            runtimeLimit: "90分以内",
            note: "家族で観たい",
            excluding: ["インセプション"]
        )
        XCTAssertTrue(prompt.contains("笑いたい"))
        XCTAssertTrue(prompt.contains("SF、コメディ"))
        XCTAssertTrue(prompt.contains("90分以内"))
        XCTAssertTrue(prompt.contains("家族で観たい"))
        XCTAssertTrue(prompt.contains("インセプション"))
    }

    func testDiscoverPromptWithoutConditions() {
        let prompt = Prompts.discoverUserPrompt(
            mood: nil, genres: [], runtimeLimit: nil, note: "  ", excluding: []
        )
        XCTAssertTrue(prompt.contains("今の気分: 指定なし"))
        XCTAssertFalse(prompt.contains("補足"))
        XCTAssertFalse(prompt.contains("除外"))
    }

    func testDiscoverPromptCapsExcludedTitlesAndNoteLength() {
        let titles = (1...40).map { "作品\($0)" }
        let prompt = Prompts.discoverUserPrompt(
            mood: nil, genres: [], runtimeLimit: nil, note: String(repeating: "あ", count: 500), excluding: titles
        )
        XCTAssertTrue(prompt.contains("作品15"))
        XCTAssertFalse(prompt.contains("作品16"))
        XCTAssertFalse(prompt.contains(String(repeating: "あ", count: 201)))
    }
}
