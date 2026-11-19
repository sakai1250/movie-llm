import XCTest
@testable import MovieLLM

final class PosterServiceTests: XCTestCase {
    private let movie = MovieRecommendation(
        title: "ファイト・クラブ", originalTitle: "Fight Club & Co", year: 1999,
        director: "", genres: [], runtimeMinutes: 0, reason: ""
    )

    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    func testReturnsNilWithoutKeyAndMakesNoRequest() async {
        var called = false
        StubURLProtocol.handler = { request in
            called = true
            return (StubURLProtocol.response(url: request.url!), Data())
        }
        let service = PosterService(secrets: InMemorySecretStore(), session: StubURLProtocol.makeSession())
        let url = await service.posterURL(for: movie)
        XCTAssertNil(url)
        XCTAssertFalse(called)
    }

    func testBuildsPosterURLAndCachesResult() async {
        var requestCount = 0
        var seenURL: URL?
        StubURLProtocol.handler = { request in
            requestCount += 1
            seenURL = request.url
            let body = #"{"results":[{"poster_path":null},{"poster_path":"/abc.jpg"}]}"#
            return (StubURLProtocol.response(url: request.url!), Data(body.utf8))
        }
        let secrets = InMemorySecretStore([.tmdb: "v3key"])
        let service = PosterService(secrets: secrets, session: StubURLProtocol.makeSession())

        let first = await service.posterURL(for: movie)
        let second = await service.posterURL(for: movie)

        XCTAssertEqual(first?.absoluteString, "https://image.tmdb.org/t/p/w342/abc.jpg")
        XCTAssertEqual(second, first)
        XCTAssertEqual(requestCount, 1)

        let query = seenURL?.absoluteString ?? ""
        XCTAssertTrue(query.contains("api_key=v3key"))
        XCTAssertTrue(query.contains("year=1999"))
        // "&" は値の一部としてエンコードされる。
        XCTAssertTrue(query.contains("query=Fight%20Club%20%26%20Co"))
    }

    func testBearerTokenIsUsedForV4Keys() async {
        var authorization: String?
        var url: URL?
        StubURLProtocol.handler = { request in
            authorization = request.value(forHTTPHeaderField: "Authorization")
            url = request.url
            return (StubURLProtocol.response(url: request.url!), Data(#"{"results":[]}"#.utf8))
        }
        let secrets = InMemorySecretStore([.tmdb: "eyJhbGciOiJIUzI1NiJ9.token"])
        let service = PosterService(secrets: secrets, session: StubURLProtocol.makeSession())
        _ = await service.posterURL(for: movie)

        XCTAssertEqual(authorization, "Bearer eyJhbGciOiJIUzI1NiJ9.token")
        XCTAssertFalse(url?.absoluteString.contains("api_key") ?? true)
    }

    func testRemembersMisses() async {
        var requestCount = 0
        StubURLProtocol.handler = { request in
            requestCount += 1
            return (StubURLProtocol.response(url: request.url!), Data(#"{"results":[]}"#.utf8))
        }
        let secrets = InMemorySecretStore([.tmdb: "v3key"])
        let service = PosterService(secrets: secrets, session: StubURLProtocol.makeSession())

        _ = await service.posterURL(for: movie)
        let afterFirst = requestCount
        _ = await service.posterURL(for: movie)
        XCTAssertEqual(requestCount, afterFirst)
    }
}
