import XCTest
@testable import MovieLLM

@MainActor
final class DiscoverViewModelTests: XCTestCase {
    private var llm: FakeLLM!
    private var viewModel: DiscoverViewModel!

    override func setUp() async throws {
        llm = FakeLLM()
        viewModel = DiscoverViewModel(llm: llm)
    }

    func testSuccessfulSearchLoadsDeduplicatedResults() async {
        llm.recommendResult = .success(
            RecommendationResponse(summary: "選びました", recommendations: [makeMovie(), makeMovie()])
        )
        viewModel.search(excluding: [])
        XCTAssertTrue(viewModel.isLoading)
        await waitUntil { !self.viewModel.isLoading }

        guard case let .loaded(response) = viewModel.phase else {
            return XCTFail("読み込み完了になるはず: \(viewModel.phase)")
        }
        XCTAssertEqual(response.summary, "選びました")
        XCTAssertEqual(response.recommendations.count, 1)
    }

    func testEmptyResultIsAFailure() async {
        llm.recommendResult = .success(RecommendationResponse(summary: "", recommendations: []))
        viewModel.search(excluding: [])
        await waitUntil { !self.viewModel.isLoading }

        guard case .failed = viewModel.phase else {
            return XCTFail("失敗扱いになるはず: \(viewModel.phase)")
        }
    }

    func testErrorIsShownAsFailureMessage() async {
        llm.recommendResult = .failure(LLMError.unavailable(.appleIntelligenceNotEnabled))
        viewModel.search(excluding: [])
        await waitUntil { !self.viewModel.isLoading }

        guard case let .failed(message) = viewModel.phase else {
            return XCTFail("失敗扱いになるはず: \(viewModel.phase)")
        }
        XCTAssertTrue(message.contains("Apple Intelligence"))
    }

    func testConditionsAndExclusionsReachThePrompt() async {
        llm.recommendResult = .success(RecommendationResponse(summary: "", recommendations: [makeMovie()]))
        viewModel.mood = .laugh
        viewModel.toggleGenre("SF")
        viewModel.toggleGenre("コメディ")
        viewModel.runtimeLimit = .short
        viewModel.note = "家族で観たい"
        viewModel.search(excluding: ["パラサイト"])
        await waitUntil { !self.viewModel.isLoading }

        XCTAssertEqual(llm.recommendPrompts.count, 1)
        let prompt = llm.recommendPrompts.first ?? ""
        XCTAssertTrue(prompt.contains("笑いたい"))
        XCTAssertTrue(prompt.contains("SF、コメディ")) // 並びは定義順
        XCTAssertTrue(prompt.contains("90分以内"))
        XCTAssertTrue(prompt.contains("パラサイト"))
    }

    func testDoesNotStartASecondSearchWhileLoading() {
        llm.recommendResult = .success(RecommendationResponse(summary: "", recommendations: [makeMovie()]))
        viewModel.search(excluding: [])
        viewModel.search(excluding: [])
        XCTAssertTrue(viewModel.isLoading)
    }

    func testToggleGenre() {
        viewModel.toggleGenre("SF")
        XCTAssertTrue(viewModel.selectedGenres.contains("SF"))
        viewModel.toggleGenre("SF")
        XCTAssertFalse(viewModel.selectedGenres.contains("SF"))
    }
}
