import XCTest
@testable import MovieLLM

@MainActor
final class ExtractorTests: XCTestCase {
    private func sampleLines(_ count: Int, prefix: String = "字幕") -> [String] {
        (1...count).map { "\(prefix)\($0)行目の内容です。" }
    }

    func testShortTranscriptStreamsDirectly() async throws {
        let llm = FakeLLM()
        llm.streamHandler = { _ in ["【材料】", "【材料】\n・玉ねぎ"] }
        var progress: [ExtractionProgress] = []
        var partials: [String] = []

        let result = try await Extractor(llm: llm).extract(
            from: Transcript(segments: ["玉ねぎを切ります"]),
            instruction: "レシピだけ",
            onProgress: { progress.append($0) },
            onPartial: { partials.append($0) }
        )

        XCTAssertEqual(result, "【材料】\n・玉ねぎ")
        XCTAssertEqual(partials, ["【材料】", "【材料】\n・玉ねぎ"])
        XCTAssertEqual(progress, [.composing])
        XCTAssertTrue(llm.respondPrompts.isEmpty)
        XCTAssertEqual(llm.streamPrompts.count, 1)
        XCTAssertTrue(llm.streamPrompts[0].contains("レシピだけ"))
        XCTAssertTrue(llm.streamPrompts[0].contains("玉ねぎを切ります"))
    }

    func testLongTranscriptCondensesSectionsBeforeComposing() async throws {
        let llm = FakeLLM()
        llm.respondHandler = { prompt in prompt.contains("（1/") ? "・メモA" : "・メモB" }
        llm.streamHandler = { _ in ["最終"] }
        var extractor = Extractor(llm: llm)
        extractor.chunkCharacters = 60
        var progress: [ExtractionProgress] = []

        let result = try await extractor.extract(
            from: Transcript(segments: sampleLines(12)),
            instruction: "要点",
            onProgress: { progress.append($0) },
            onPartial: { _ in }
        )

        let sections = llm.respondPrompts.count
        XCTAssertGreaterThan(sections, 1)
        XCTAssertEqual(result, "最終")
        XCTAssertEqual(progress.first, .reading(current: 1, total: sections))
        XCTAssertEqual(progress.last, .composing)
        XCTAssertEqual(progress.count, sections + 1)
        XCTAssertTrue(llm.streamPrompts[0].contains("・メモA"))
        XCTAssertTrue(llm.streamPrompts[0].contains("・メモB"))
        XCTAssertFalse(llm.streamPrompts[0].contains("1行目の内容"))
    }

    func testIrrelevantSectionsAreOmitted() async throws {
        let llm = FakeLLM()
        llm.respondHandler = { prompt in prompt.contains("（1/") ? "・大事なメモ" : "なし" }
        llm.streamHandler = { _ in ["完了"] }
        var extractor = Extractor(llm: llm)
        extractor.chunkCharacters = 60

        _ = try await extractor.extract(
            from: Transcript(segments: sampleLines(12)),
            instruction: "x",
            onProgress: { _ in },
            onPartial: { _ in }
        )

        XCTAssertTrue(llm.streamPrompts[0].contains("・大事なメモ"))
        XCTAssertFalse(llm.streamPrompts[0].contains("なし"))
    }

    func testThrowsNothingFoundWhenAllSectionsReturnNone() async {
        let llm = FakeLLM()
        llm.respondHandler = { _ in "なし。" }
        var extractor = Extractor(llm: llm)
        extractor.chunkCharacters = 60

        do {
            _ = try await extractor.extract(
                from: Transcript(segments: sampleLines(12)),
                instruction: "x",
                onProgress: { _ in },
                onPartial: { _ in }
            )
            XCTFail("Expected nothingFound")
        } catch {
            XCTAssertEqual(error as? ExtractionError, .nothingFound)
        }
        XCTAssertTrue(llm.streamPrompts.isEmpty)
    }

    func testSplitsSectionOnContextOverflow() async throws {
        let llm = FakeLLM()
        var failedOnce = false
        llm.respondHandler = { prompt in
            if !failedOnce && prompt.contains("（1/") {
                failedOnce = true
                throw LLMError.contextTooLong
            }
            return "・メモ"
        }
        llm.streamHandler = { _ in ["完了"] }
        var extractor = Extractor(llm: llm)
        extractor.chunkCharacters = 60

        let result = try await extractor.extract(
            from: Transcript(segments: sampleLines(8)),
            instruction: "x",
            onProgress: { _ in },
            onPartial: { _ in }
        )

        XCTAssertEqual(result, "完了")
        let firstSection = llm.respondPrompts[0]
        XCTAssertTrue(llm.respondPrompts[1].count < firstSection.count)
        XCTAssertTrue(llm.respondPrompts[2].count < firstSection.count)
    }

    func testMergesNotesWhenExceedingLimit() async throws {
        let llm = FakeLLM()
        let longNote = String(repeating: "あ", count: 80)
        llm.respondHandler = { prompt in prompt.contains("まとめ直して") ? "・統合メモ" : longNote }
        llm.streamHandler = { _ in ["完了"] }
        var extractor = Extractor(llm: llm)
        extractor.chunkCharacters = 60
        extractor.noteCharacters = 200

        _ = try await extractor.extract(
            from: Transcript(segments: sampleLines(12)),
            instruction: "x",
            onProgress: { _ in },
            onPartial: { _ in }
        )

        XCTAssertTrue(llm.respondPrompts.contains { $0.contains("まとめ直して") })
        XCTAssertTrue(llm.streamPrompts[0].count < 1200)
    }

    func testEmptyTranscriptAndEmptyOutputThrow() async {
        let llm = FakeLLM()
        do {
            _ = try await Extractor(llm: llm).extract(
                from: Transcript(segments: []),
                instruction: "x",
                onProgress: { _ in },
                onPartial: { _ in }
            )
            XCTFail("Expected emptyTranscript")
        } catch {
            XCTAssertEqual(error as? ExtractionError, .emptyTranscript)
        }

        do {
            _ = try await Extractor(llm: llm).extract(
                from: Transcript(segments: ["a"]),
                instruction: "x",
                onProgress: { _ in },
                onPartial: { _ in }
            )
            XCTFail("Expected nothingFound")
        } catch {
            XCTAssertEqual(error as? ExtractionError, .nothingFound)
        }
    }

    func testPropagatesLLMError() async {
        let llm = FakeLLM()
        llm.respondHandler = { _ in throw LLMError.guardrail }
        var extractor = Extractor(llm: llm)
        extractor.chunkCharacters = 60

        do {
            _ = try await extractor.extract(
                from: Transcript(segments: sampleLines(12)),
                instruction: "x",
                onProgress: { _ in },
                onPartial: { _ in }
            )
            XCTFail("Expected guardrail error")
        } catch {
            XCTAssertEqual(error as? LLMError, .guardrail)
        }
    }

    func testIsNoneDetection() {
        for text in ["なし", "なし。", " なし ", "・なし", ""] {
            XCTAssertTrue(Extractor.isNone(text), text)
        }
        for text in ["なしのみ", "・玉ねぎ"] {
            XCTAssertFalse(Extractor.isNone(text), text)
        }
    }

    func testHalvesSplitNearNewline() {
        XCTAssertEqual(Extractor.halves(of: "あいう\nえお"), ["あいう", "えお"])
        XCTAssertEqual(Extractor.halves(of: "あいうえ"), ["あい", "うえ"])
    }
}
