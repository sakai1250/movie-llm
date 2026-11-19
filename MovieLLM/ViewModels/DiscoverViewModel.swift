import Foundation

enum Mood: String, CaseIterable, Identifiable {
    case laugh = "笑いたい"
    case cry = "泣きたい"
    case thrill = "ハラハラしたい"
    case cozy = "ほっこりしたい"
    case think = "考えさせられたい"
    case refresh = "スカッとしたい"
    case wonder = "ワクワクしたい"

    var id: String { rawValue }
}

enum RuntimeLimit: String, CaseIterable, Identifiable {
    case any = "指定なし"
    case short = "〜90分"
    case medium = "〜120分"

    var id: String { rawValue }

    /// プロンプトに入れる表現。指定なしは nil。
    var promptText: String? {
        switch self {
        case .any: return nil
        case .short: return "90分以内"
        case .medium: return "120分以内"
        }
    }
}

enum DiscoverPhase {
    case idle
    case loading
    case loaded(RecommendationResponse)
    case failed(String)
}

@MainActor
final class DiscoverViewModel: ObservableObject {
    static let genres = [
        "アクション", "SF", "ミステリー", "サスペンス", "ホラー", "コメディ",
        "ロマンス", "ドラマ", "アニメ", "ファンタジー", "ドキュメンタリー",
    ]

    @Published var mood: Mood?
    @Published var selectedGenres: Set<String> = []
    @Published var runtimeLimit: RuntimeLimit = .any
    @Published var note = ""
    @Published private(set) var phase: DiscoverPhase = .idle

    private let llm: LocalLLM
    private var searchTask: Task<Void, Never>?

    init(llm: LocalLLM) {
        self.llm = llm
    }

    var isLoading: Bool {
        if case .loading = phase { return true }
        return false
    }

    func toggleGenre(_ genre: String) {
        if selectedGenres.contains(genre) {
            selectedGenres.remove(genre)
        } else {
            selectedGenres.insert(genre)
        }
    }

    func search(excluding titles: [String]) {
        guard !isLoading else { return }
        phase = .loading

        let prompt = Prompts.discoverUserPrompt(
            mood: mood?.rawValue,
            genres: Self.genres.filter(selectedGenres.contains),
            runtimeLimit: runtimeLimit.promptText,
            note: note,
            excluding: titles
        )
        let llm = self.llm
        searchTask = Task { [weak self] in
            do {
                let response = try await llm.recommend(system: Prompts.discoverSystem, prompt: prompt)
                    .deduplicated()
                self?.phase = response.recommendations.isEmpty
                    ? .failed("おすすめを作れませんでした。条件を変えて、もう一度お試しください。")
                    : .loaded(response)
            } catch {
                guard !Task.isCancelled else { return }
                self?.phase = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        searchTask?.cancel()
        if isLoading { phase = .idle }
    }
}
