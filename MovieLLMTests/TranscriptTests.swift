import XCTest
@testable import MovieLLM

final class TranscriptTests: XCTestCase {
    // MARK: - URL

    func testVideoIDFromCommonURLForms() {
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

    func testVideoIDRejectsOtherInput() {
        let inputs = [
            "", "こんにちは", "https://example.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=short", "https://www.youtube.com/", "https://youtu.be/",
        ]
        for input in inputs {
            XCTAssertNil(YouTubeURL.videoID(from: input), input)
        }
    }

    // MARK: - 貼り付け

    func testPastedTextDropsBlankLines() {
        let transcript = Transcript(pasted: "  一行目 \n\n二行目\n   \n")
        XCTAssertEqual(transcript.segments, ["一行目", "二行目"])
        XCTAssertEqual(transcript.text, "一行目\n二行目")
    }

    // MARK: - 字幕 XML

    func testParsesParagraphFormatWithWordTags() {
        let xml = """
        <?xml version="1.0" encoding="utf-8" ?><timedtext format="3"><body>
        <p t="0" d="1000">玉ねぎを<s>切り</s>ます</p>
        <p t="1000" d="1000">[音楽]</p>
        <p t="2000" d="1000">♪ ラララ ♪</p>
        <p t="3000" d="1000">
        </p>
        <p t="4000" d="1000">塩&amp;#39;こしょう&amp;quot;少々</p>
        <p t="5000" d="1000">一行目
        二行目</p>
        </body></timedtext>
        """
        XCTAssertEqual(
            CaptionParser.segments(fromXML: Data(xml.utf8)),
            ["玉ねぎを切ります", "塩'こしょう\"少々", "一行目 二行目"]
        )
    }

    func testParsesLegacyTextFormat() {
        let xml = #"<transcript><text start="0" dur="1">ひとつめ</text><text start="1" dur="1">ふたつめ</text></transcript>"#
        XCTAssertEqual(CaptionParser.segments(fromXML: Data(xml.utf8)), ["ひとつめ", "ふたつめ"])
    }

    func testBrokenXMLGivesNoSegments() {
        XCTAssertTrue(CaptionParser.segments(fromXML: Data("not xml".utf8)).isEmpty)
    }

    // MARK: - 分割

    func testChunksPackWholeLinesUnderTheLimit() {
        let segments = ["あいうえお", "かきくけこ", "さしすせそ", "たちつてと"]
        let chunks = TranscriptChunker.chunks(from: segments, maxCharacters: 12)
        XCTAssertEqual(chunks, ["あいうえお\nかきくけこ", "さしすせそ\nたちつてと"])
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 12 })
    }

    func testChunksKeepEverythingInOrder() {
        let segments = (1...50).map { "字幕その\($0)です。" }
        let chunks = TranscriptChunker.chunks(from: segments, maxCharacters: 40)
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 40 })
        XCTAssertEqual(chunks.joined(separator: "\n"), segments.joined(separator: "\n"))
    }

    func testLongSingleLineIsSplitNearASentenceEnd() {
        let line = "あいうえおかきくけこ。さしすせそたちつてと。なにぬねのはひふへほ"
        let pieces = TranscriptChunker.split(line, maxCharacters: 14)
        XCTAssertEqual(pieces.joined(), line)
        XCTAssertTrue(pieces.allSatisfy { $0.count <= 14 })
        XCTAssertTrue(pieces[0].hasSuffix("。"))
    }

    func testLongLineWithoutPunctuationIsSplitByCount() {
        let line = String(repeating: "あ", count: 25)
        let pieces = TranscriptChunker.split(line, maxCharacters: 10)
        XCTAssertEqual(pieces.map(\.count), [10, 10, 5])
    }

    func testNoSegmentsGivesNoChunks() {
        XCTAssertTrue(TranscriptChunker.chunks(from: [], maxCharacters: 100).isEmpty)
    }
}
