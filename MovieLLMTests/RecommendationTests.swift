import XCTest
@testable import MovieLLM

final class RecommendationTests: XCTestCase {
    private let sampleJSON = """
    {
      "summary": "笑えて温かい作品を選びました。",
      "recommendations": [
        {
          "title": "グランド・ブダペスト・ホテル",
          "originalTitle": "The Grand Budapest Hotel",
          "year": 2014,
          "director": "ウェス・アンダーソン",
          "genres": ["コメディ", "ドラマ"],
          "runtimeMinutes": 99,
          "reason": "軽やかなユーモアと美しい画づくりが楽しめます。"
        },
        {
          "title": "グランド・ブダペスト・ホテル",
          "originalTitle": "The Grand Budapest Hotel",
          "year": 2014,
          "director": "ウェス・アンダーソン",
          "genres": ["コメディ"],
          "runtimeMinutes": 99,
          "reason": "重複したエントリ。"
        }
      ]
    }
    """

    func testDecodesStructuredOutputAndRemovesDuplicates() throws {
        let response = try RecommendationResponse.decode(from: sampleJSON)
        XCTAssertEqual(response.summary, "笑えて温かい作品を選びました。")
        XCTAssertEqual(response.recommendations.count, 1)
        XCTAssertEqual(response.recommendations[0].title, "グランド・ブダペスト・ホテル")
        XCTAssertEqual(response.recommendations[0].year, 2014)
    }

    func testDecodesJSONWrappedInExtraText() throws {
        let wrapped = "結果です:\n```json\n\(sampleJSON)\n```"
        let response = try RecommendationResponse.decode(from: wrapped)
        XCTAssertEqual(response.recommendations.count, 1)
    }

    func testThrowsOnGarbage() {
        XCTAssertThrowsError(try RecommendationResponse.decode(from: "JSONではありません")) { error in
            XCTAssertEqual(error as? ClaudeError, .decoding)
        }
    }

    func testMetaLineSkipsUnknownParts() {
        let movie = MovieRecommendation(
            title: "T", originalTitle: "T", year: 2000, director: "", genres: [], runtimeMinutes: 0, reason: "r"
        )
        XCTAssertEqual(movie.metaLine, "2000年")
    }

    func testIdIsStableAndCaseInsensitive() {
        let a = MovieRecommendation(
            title: "A", originalTitle: "Inception", year: 2010, director: "", genres: [], runtimeMinutes: 0, reason: ""
        )
        let b = MovieRecommendation(
            title: "B", originalTitle: "INCEPTION", year: 2010, director: "", genres: [], runtimeMinutes: 0, reason: ""
        )
        XCTAssertEqual(a.id, b.id)
    }

    func testSchemaListsEveryPropertyAsRequiredAndForbidsExtras() throws {
        let schema = Prompts.recommendationSchema
        XCTAssertEqual(schema["additionalProperties"] as? Bool, false)

        let rootProperties = try XCTUnwrap(schema["properties"] as? [String: Any])
        let recommendations = try XCTUnwrap(rootProperties["recommendations"] as? [String: Any])
        let item = try XCTUnwrap(recommendations["items"] as? [String: Any])
        XCTAssertEqual(item["additionalProperties"] as? Bool, false)

        let properties = try XCTUnwrap(item["properties"] as? [String: Any])
        let required = try XCTUnwrap(item["required"] as? [String])
        XCTAssertEqual(Set(properties.keys), Set(required))

        // Swift の型（Codable）の項目名と一致していること。
        let encoded = try JSONEncoder().encode(
            MovieRecommendation(
                title: "t", originalTitle: "o", year: 1, director: "d", genres: [], runtimeMinutes: 1, reason: "r"
            )
        )
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any]).keys
        XCTAssertEqual(Set(keys), Set(required))

        // JSON として直列化できること。
        XCTAssertTrue(JSONSerialization.isValidJSONObject(schema))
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
}
