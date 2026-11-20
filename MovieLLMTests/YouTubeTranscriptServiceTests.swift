import XCTest
@testable import MovieLLM

final class YouTubeTranscriptServiceTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func track(_ language: String, kind: String? = nil) -> CaptionTrack {
        CaptionTrack(baseUrl: "https://www.youtube.com/api/timedtext?lang=\(language)\(kind.map { "&kind=\($0)" } ?? "")",
                     languageCode: language, kind: kind)
    }

    // MARK: - 字幕の選び方

    func testPrefersManualCaptionsInThePreferredLanguage() {
        let tracks = [track("en"), track("ja", kind: "asr"), track("ja")]
        let chosen = YouTubeTranscriptService.chooseTrack(tracks, preferredLanguages: ["ja", "en"])
        XCTAssertEqual(chosen, track("ja"))
    }

    func testFallsBackToGeneratedCaptionsInThePreferredLanguage() {
        let tracks = [track("en"), track("ja", kind: "asr")]
        let chosen = YouTubeTranscriptService.chooseTrack(tracks, preferredLanguages: ["ja", "en"])
        XCTAssertEqual(chosen, track("ja", kind: "asr"))
    }

    func testMatchesRegionalVariants() {
        let chosen = YouTubeTranscriptService.chooseTrack([track("pt-BR"), track("en-US")], preferredLanguages: ["en"])
        XCTAssertEqual(chosen, track("en-US"))
    }

    func testFallsBackToAnyTrackWhenNoPreferenceMatches() {
        let chosen = YouTubeTranscriptService.chooseTrack([track("de", kind: "asr"), track("fr")], preferredLanguages: ["ja"])
        XCTAssertEqual(chosen, track("fr"))
        XCTAssertNil(YouTubeTranscriptService.chooseTrack([], preferredLanguages: ["ja"]))
    }

    // MARK: - 通信

    private func service() -> YouTubeTranscriptService {
        YouTubeTranscriptService(session: StubURLProtocol.makeSession(), preferredLanguages: ["ja"])
    }

    private func playerJSON(status: String = "OK", reason: String? = nil, tracks: [[String: Any]]? = nil) -> Data {
        var playability: [String: Any] = ["status": status]
        if let reason { playability["reason"] = reason }
        var object: [String: Any] = [
            "playabilityStatus": playability,
            "videoDetails": ["title": "絶品カレー"],
        ]
        if let tracks {
            object["captions"] = ["playerCaptionsTracklistRenderer": ["captionTracks": tracks]]
        }
        return try! JSONSerialization.data(withJSONObject: object)
    }

    func testFetchesPlayerThenCaptionsAndParsesThem() async throws {
        let captionURL = "https://www.youtube.com/api/timedtext?v=abc&lang=ja"
        var requestedURLs: [String] = []
        StubURLProtocol.handler = { request in
            let url = request.url!
            requestedURLs.append(url.path)
            if url.path.hasSuffix("/player") {
                XCTAssertEqual(request.httpMethod, "POST")
                return (StubURLProtocol.response(url: url), self.playerJSON(tracks: [
                    ["baseUrl": captionURL, "languageCode": "ja"],
                ]))
            }
            let xml = #"<timedtext format="3"><body><p t="0" d="1">玉ねぎを切る</p><p t="1" d="1">炒める</p></body></timedtext>"#
            return (StubURLProtocol.response(url: url), Data(xml.utf8))
        }

        let transcript = try await service().transcript(videoID: "dQw4w9WgXcQ")

        XCTAssertEqual(transcript.title, "絶品カレー")
        XCTAssertEqual(transcript.languageCode, "ja")
        XCTAssertEqual(transcript.segments, ["玉ねぎを切る", "炒める"])
        XCTAssertEqual(requestedURLs, ["/youtubei/v1/player", "/api/timedtext"])
    }

    func testVideoWithoutCaptionTracks() async {
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!), self.playerJSON(tracks: []))
        }
        await assertThrows(SourceError.noCaptions) { _ = try await self.service().transcript(videoID: "dQw4w9WgXcQ") }
    }

    func testUnplayableVideoReportsTheReason() async {
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!), self.playerJSON(status: "LOGIN_REQUIRED", reason: "非公開の動画です"))
        }
        await assertThrows(SourceError.unplayable("非公開の動画です")) {
            _ = try await self.service().transcript(videoID: "dQw4w9WgXcQ")
        }
    }

    func testEmptyCaptionFileMeansNoCaptions() async {
        StubURLProtocol.handler = { request in
            let url = request.url!
            if url.path.hasSuffix("/player") {
                return (StubURLProtocol.response(url: url), self.playerJSON(tracks: [
                    ["baseUrl": "https://www.youtube.com/api/timedtext?x=1", "languageCode": "ja"],
                ]))
            }
            return (StubURLProtocol.response(url: url), Data("<timedtext/>".utf8))
        }
        await assertThrows(SourceError.noCaptions) { _ = try await self.service().transcript(videoID: "dQw4w9WgXcQ") }
    }

    func testHTTPErrorBecomesNetworkError() async {
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!, status: 429), Data())
        }
        await assertThrows(SourceError.network("HTTP 429")) { _ = try await self.service().transcript(videoID: "dQw4w9WgXcQ") }
    }

    func testGarbageResponseIsMalformed() async {
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!), Data("<html>".utf8))
        }
        await assertThrows(SourceError.malformed) { _ = try await self.service().transcript(videoID: "dQw4w9WgXcQ") }
    }

    func testEveryErrorHasAMessage() {
        let errors: [SourceError] = [
            .unplayable("x"), .noCaptions, .network("x"), .malformed, .notHTML, .emptyPage, .unsupportedFile, .noAudio,
            .noSpeech, .speechUnavailable, .speechLanguageUnsupported, .speechFailed("x"),
        ]
        for error in errors { XCTAssertFalse((error.errorDescription ?? "").isEmpty) }
    }

    private func assertThrows(
        _ expected: SourceError, file: StaticString = #filePath, line: UInt = #line,
        _ body: () async throws -> Void
    ) async {
        do {
            try await body()
            XCTFail("エラーになるはずでした", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? SourceError, expected, file: file, line: line)
        }
    }
}
