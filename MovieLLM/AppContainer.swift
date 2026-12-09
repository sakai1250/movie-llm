import Foundation

#if DEBUG
private struct ScreenshotAvailableLLM: LocalLLM {
    var availability: LLMAvailability { .available }
    func respond(system: String, prompt: String, maxTokens: Int) async throws -> String { "" }
    func stream(system: String, prompt: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}
#endif

@MainActor
final class AppContainer: ObservableObject {
    let llmStatus: LLMStatus
    let extract: ExtractViewModel
    let tutorial: TutorialController

    init() {
        #if DEBUG
        if let scene = ProcessInfo.processInfo.environment["APPSTORE_SCENE"] {
            let demoLLM = ScreenshotAvailableLLM()
            self.llmStatus = LLMStatus(llm: demoLLM)
            let store = InMemorySessionStore(initial: Self.demoSessions)
            let vm = ExtractViewModel(
                llm: demoLLM,
                youtube: YouTubeTranscriptService(),
                web: WebPageService(),
                speech: SpeechMediaTranscriber(),
                sessions: store
            )
            let defaults = UserDefaults(suiteName: "ScreenshotDefaults") ?? .standard
            defaults.set(true, forKey: "hasCompletedSpotlightTutorial")
            self.tutorial = TutorialController(defaults: defaults)
            Self.configure(vm: vm, scene: scene)
            self.extract = vm
            return
        }
        #endif

        let llm = AppleIntelligenceLLM()
        self.llmStatus = LLMStatus(llm: llm)
        self.extract = ExtractViewModel(
            llm: llm,
            youtube: YouTubeTranscriptService(),
            web: WebPageService(),
            speech: SpeechMediaTranscriber(),
            sessions: FileSessionStore()
        )
        self.tutorial = TutorialController()
    }

    #if DEBUG
    private static var demoSessions: [SavedSession] {
        let now = Date()
        return [
            SavedSession(
                id: UUID(),
                title: "基本の肉じゃが｜失敗しない黄金比レシピ",
                updatedAt: now.addingTimeInterval(-300),
                transcript: Transcript(title: "基本の肉じゃが｜失敗しない黄金比レシピ", segments: ["材料と手順"]),
                messages: [
                    .init(role: .user, text: ExtractionPreset.all[0].instruction),
                    .init(
                        role: .assistant,
                        text: """
                        【材料（2人分）】
                        ・牛こま切れ肉 150g
                        ・じゃがいも 3個（大きめの乱切り）
                        ・玉ねぎ 1個（くし形切り）
                        ・だし汁 200ml
                        ・醤油・みりん・酒 各大さじ2、砂糖 大さじ1

                        【手順】
                        1. 鍋に油を熱し、牛肉と野菜を中火でさっと炒める。
                        2. だし汁と調味料を加え、落とし蓋をして弱めの中火で15分煮る。
                        3. 火を止めて10分置き、味を含ませる。

                        【コツ・注意点】
                        ・煮崩れを防ぐため、じゃがいもは水にさらしすぎない。
                        ・一度冷ますことで中まで味が染み込む。
                        """
                    ),
                    .init(role: .user, text: "だし汁がない場合は水でも代用できますか？"),
                    .init(
                        role: .assistant,
                        text: "水 200ml に顆粒和風だし 小さじ1 を混ぜて代用できると案内されています。"
                    ),
                ]
            ),
            SavedSession(
                id: UUID(),
                title: "定例ミーティング録音_11月.m4a",
                updatedAt: now.addingTimeInterval(-7_200),
                transcript: Transcript(segments: ["録音メモ"]),
                messages: [
                    .init(role: .user, text: ExtractionPreset.all[1].instruction),
                    .init(role: .assistant, text: "【要点】\n・来週火曜までにベータ版のテスト項目を確定\n・初回起動時の操作ガイドを追加して導線を整理"),
                ]
            ),
            SavedSession(
                id: UUID(),
                title: "確定申告で必要な控除書類のまとめ",
                updatedAt: now.addingTimeInterval(-86_400),
                transcript: Transcript(title: "確定申告で必要な控除書類のまとめ", segments: ["記事本文"]),
                messages: [
                    .init(role: .user, text: ExtractionPreset.all[2].instruction),
                    .init(role: .assistant, text: "【必要なもの】\n・マイナンバーカード\n・源泉徴収票または支払調書\n・医療費通知書、各種控除証明書"),
                ]
            ),
            SavedSession(
                id: UUID(),
                title: "秋冬キャンプの基本装備チェックリスト",
                updatedAt: now.addingTimeInterval(-172_800),
                transcript: Transcript(title: "秋冬キャンプの基本装備チェックリスト", segments: ["記事本文"]),
                messages: [
                    .init(role: .user, text: ExtractionPreset.all[3].instruction),
                    .init(role: .assistant, text: "【数字・固有名詞】\n・快適使用温度 -5℃ 以下のシュラフ\n・R値 4.0 以上の断熱マット\n・一酸化炭素チェッカー"),
                ]
            ),
        ]
    }

    private static func configure(vm: ExtractViewModel, scene: String) {
        switch scene {
        case "1":
            vm.inputKind = .url
            vm.urlText = "https://youtu.be/K8xR2mN9pQ4"
            vm.apply(ExtractionPreset.all[0])
        case "2":
            if let first = vm.history.first {
                vm.resume(first)
            }
        case "3":
            let dummyURL = URL(fileURLWithPath: "/tmp/定例ミーティング録音_11月.m4a")
            vm.attach(file: dummyURL, displayName: "定例ミーティング録音_11月.m4a")
            vm.apply(ExtractionPreset.all[1])
        case "4":
            if let first = vm.history.first {
                vm.resume(first)
            }
        default:
            break
        }
    }
    #endif
}
