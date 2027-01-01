import XCTest
@testable import MovieLLM

final class TranscriptTests: XCTestCase {
    func testVideoIDParsing() {
        let id = "dQw4w9WgXcQ"
        let inputs = [
            "https://www.youtube.com/watch?v=\(id)",
            "https://www.youtube.com/watch?v=\(id)&t=30s&list=PLabc",
            "https://m.youtube.com/watch?v=\(id)",
            "https://youtu.be/\(id)?si=xyz",
            "https://www.youtube.com/shorts/\(id)",
            "https://www.youtube.com/embed/\(id)",
            "https://www.youtube.com/live/\(id)",
            "youtube.com/watch?v=\(id)",
            "  \(id)  ",
        ]
        for input in inputs {
            XCTAssertEqual(YouTubeURL.videoID(from: input), id, input)
        }
    }

    func testVideoIDRejectsInvalidInputs() {
        let inputs = [
            "", "こんにちは", "https://example.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=short", "https://www.youtube.com/", "https://youtu.be/",
        ]
        for input in inputs {
            XCTAssertNil(YouTubeURL.videoID(from: input), input)
        }
    }

    func testPastedTranscriptOmitsBlankLines() {
        let transcript = Transcript(pasted: "  一行目 \n\n二行目\n   \n")
        XCTAssertEqual(transcript.segments, ["一行目", "二行目"])
        XCTAssertEqual(transcript.text, "一行目\n二行目")
    }

    func testPastedVideoTranscriptDropsTimestampLines() {
        let transcript = Transcript(pasted: "0:00\n玉ねぎを切ります\n0:05\n塩を少々\n1:02:03\n煮込みます")
        XCTAssertEqual(transcript.segments, ["玉ねぎを切ります", "塩を少々", "煮込みます"])
    }

    func testPastedVideoTranscriptDropsLeadingTimestamps() {
        let transcript = Transcript(pasted: "0:00 こんにちは\n0:05 玉ねぎを切ります\n0:12 塩を少々")
        XCTAssertEqual(transcript.segments, ["こんにちは", "玉ねぎを切ります", "塩を少々"])
    }

    func testPastedScheduleKeepsItsTimes() {
        let lines = ["9:00 集合", "10:30 出発", "12:00 昼食", "18:00 解散"]
        XCTAssertEqual(Transcript(pasted: lines.joined(separator: "\n")).segments, lines)
    }

    func testPastedRatioInsideATranscriptSurvives() {
        let transcript = Transcript(pasted: "0:00\n1:10 の割合で割ります\n0:30\n混ぜます\n1:20\n完成です")
        XCTAssertEqual(transcript.segments, ["1:10 の割合で割ります", "混ぜます", "完成です"])
    }

    func testSourceErrorDescriptionsAreNonEmpty() {
        let errors: [SourceError] = [
            .youtubeLink, .network("x"), .malformed, .notHTML, .emptyPage, .unsupportedFile, .noAudio,
            .noSpeech, .speechUnavailable, .speechLanguageUnsupported, .speechFailed("x"),
        ]
        for error in errors {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty)
        }
    }

    func testChunksStayWithinMaxLength() {
        let segments = ["あいうえお", "かきくけこ", "さしすせそ", "たちつてと"]
        let chunks = TranscriptChunker.chunks(from: segments, maxCharacters: 12)
        XCTAssertEqual(chunks, ["あいうえお\nかきくけこ", "さしすせそ\nたちつてと"])
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 12 })
    }

    func testChunksPreserveSegmentOrder() {
        let segments = (1...50).map { "字幕その\($0)です。" }
        let chunks = TranscriptChunker.chunks(from: segments, maxCharacters: 40)
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 40 })
        XCTAssertEqual(chunks.joined(separator: "\n"), segments.joined(separator: "\n"))
    }

    func testSplitLongLineAtSentenceBoundary() {
        let line = "あいうえおかきくけこ。さしすせそたちつてと。なにぬねのはひふへほ"
        let pieces = TranscriptChunker.split(line, maxCharacters: 14)
        XCTAssertEqual(pieces.joined(), line)
        XCTAssertTrue(pieces.allSatisfy { $0.count <= 14 })
        XCTAssertTrue(pieces[0].hasSuffix("。"))
    }

    func testSplitLongLineWithoutPunctuation() {
        let line = String(repeating: "あ", count: 25)
        let pieces = TranscriptChunker.split(line, maxCharacters: 10)
        XCTAssertEqual(pieces.map(\.count), [10, 10, 5])
    }

    func testEmptySegmentsProduceNoChunks() {
        XCTAssertTrue(TranscriptChunker.chunks(from: [], maxCharacters: 100).isEmpty)
    }
}
