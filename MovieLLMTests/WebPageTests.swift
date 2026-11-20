import XCTest
@testable import MovieLLM

final class WebPageTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    // MARK: - URL

    func testWebURLAcceptsHTTPAndBareDomains() {
        XCTAssertEqual(WebURL.url(from: "https://example.com/a?b=1")?.absoluteString, "https://example.com/a?b=1")
        XCTAssertEqual(WebURL.url(from: "http://example.com")?.scheme, "http")
        XCTAssertEqual(WebURL.url(from: " example.com/recipe ")?.absoluteString, "https://example.com/recipe")
    }

    func testWebURLRejectsOtherInput() {
        for input in ["", "これは URL ではない", "hello", "ftp://example.com", "https://localhost", "two words.com", "example."] {
            XCTAssertNil(WebURL.url(from: input), input)
        }
    }

    // MARK: - HTML

    func testExtractDropsNoiseAndKeepsBodyText() {
        let html = """
        <html><head><title>肉じゃが | レシピ</title><style>.a{color:red}</style>
        <script>var x = "広告";</script></head>
        <body><header>サイトのロゴ</header><nav><li>ホーム</li></nav>
        <h1>肉じゃが</h1>
        <p>材料:&nbsp;じゃがいも&amp;玉ねぎ</p>
        <ul><li>牛肉 200g</li><li>しょうゆ 大さじ2</li></ul>
        <!-- コメント -->
        <footer>© 2026 サイト</footer></body></html>
        """
        let page = HTMLText.extract(from: html)
        XCTAssertEqual(page.title, "肉じゃが | レシピ")
        XCTAssertEqual(page.lines, ["肉じゃが", "材料: じゃがいも&玉ねぎ", "牛肉 200g", "しょうゆ 大さじ2"])
    }

    func testExtractPrefersTheMainContentWhenItIsSubstantial() {
        let article = String(repeating: "本文の一文です。", count: 40)
        let html = "<body><div>関連記事のリンク</div><main><p>\(article)</p></main><div>おすすめ</div></body>"
        let page = HTMLText.extract(from: html)
        XCTAssertEqual(page.lines, [article])
    }

    func testExtractIgnoresATinyMainContainer() {
        let html = "<body><p>本文その1</p><main><p>短い</p></main><p>本文その2</p></body>"
        XCTAssertEqual(HTMLText.extract(from: html).lines, ["本文その1", "短い", "本文その2"])
    }

    func testOpenGraphTitleWinsAndEntitiesAreDecoded() {
        let html = #"<head><title>fallback</title><meta property="og:title" content="A &amp; B &#12354;&#x3044;"></head>"#
        XCTAssertEqual(HTMLText.title(in: html), "A & B あい")
    }

    func testDecodeEntitiesLeavesUnknownOnesAlone() {
        XCTAssertEqual(HTMLText.decodeEntities("&lt;b&gt; &unknown; &amp;amp; 100%"), "<b> &unknown; &amp; 100%")
    }

    func testConsecutiveDuplicateLinesAreMerged() {
        XCTAssertEqual(HTMLText.lines(from: "<p>同じ</p><p>同じ</p><p>違う</p><p>同じ</p>"), ["同じ", "違う", "同じ"])
    }

    // MARK: - 文字コード

    func testDecodesShiftJISUsingTheHeader() throws {
        let data = try XCTUnwrap("<p>日本語のページ</p>".data(using: .shiftJIS))
        XCTAssertEqual(HTMLDecoder.string(from: data, contentType: "text/html; charset=Shift_JIS"), "<p>日本語のページ</p>")
    }

    func testDecodesEUCJPUsingTheMetaTag() throws {
        let html = #"<meta charset="euc-jp"><p>日本語のページ</p>"#
        let data = try XCTUnwrap(html.data(using: .japaneseEUC))
        XCTAssertEqual(HTMLDecoder.string(from: data, contentType: "text/html"), html)
    }

    func testFallsBackToUTF8() {
        XCTAssertEqual(HTMLDecoder.string(from: Data("<p>日本語</p>".utf8), contentType: nil), "<p>日本語</p>")
    }

    // MARK: - 取得

    private func service(maxCharacters: Int = 30_000) -> WebPageService {
        WebPageService(session: StubURLProtocol.makeSession(), maxCharacters: maxCharacters)
    }

    private func respond(_ body: String, status: Int = 200, contentType: String = "text/html; charset=utf-8") {
        StubURLProtocol.handler = { request in
            (StubURLProtocol.response(url: request.url!, status: status, headers: ["Content-Type": contentType]), Data(body.utf8))
        }
    }

    func testFetchesAndExtractsAPage() async throws {
        respond("<title>カレー</title><body><p>玉ねぎを炒める</p><p>水を入れる</p></body>")
        let transcript = try await service().page(url: URL(string: "https://example.com/curry")!)
        XCTAssertEqual(transcript.title, "カレー")
        XCTAssertEqual(transcript.segments, ["玉ねぎを炒める", "水を入れる"])
    }

    func testNonHTMLContentIsRejected() async {
        respond("%PDF-1.7", contentType: "application/pdf")
        await assertThrows(.notHTML)
    }

    func testHTTPErrorBecomesNetworkError() async {
        respond("", status: 404)
        await assertThrows(.network("HTTP 404"))
    }

    func testPageWithoutTextIsEmpty() async {
        respond("<html><body><script>app()</script></body></html>")
        await assertThrows(.emptyPage)
    }

    func testLongPagesAreClippedAtLineBoundaries() async throws {
        let paragraphs = (1...20).map { "<p>これは\($0)番目の段落です。</p>" }.joined()
        respond("<body>\(paragraphs)</body>")
        let transcript = try await service(maxCharacters: 60).page(url: URL(string: "https://example.com/long")!)
        XCTAssertLessThan(transcript.segments.count, 20)
        XCTAssertGreaterThan(transcript.segments.count, 0)
        XCTAssertLessThanOrEqual(transcript.text.count, 60)
        XCTAssertEqual(transcript.segments.first, "これは1番目の段落です。")
    }

    private func assertThrows(_ expected: SourceError, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await service().page(url: URL(string: "https://example.com/x")!)
            XCTFail("エラーになるはずでした", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? SourceError, expected, file: file, line: line)
        }
    }
}
