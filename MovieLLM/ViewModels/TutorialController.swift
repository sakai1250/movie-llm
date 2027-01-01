import CoreGraphics
import Foundation

@MainActor
final class TutorialController: ObservableObject {
    enum Step: Int, CaseIterable, Identifiable {
        case source = 0
        case instruction
        case run
        case history

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .source:
                return "取り出す元を選ぶ"
            case .instruction:
                return "抜き出す内容を指定"
            case .run:
                return "ぬき出して追加質問"
            case .history:
                return "履歴からいつでも再開"
            }
        }

        var message: String {
            switch self {
            case .source:
                return "記事の URL、端末内の動画・音声ファイル、コピーした文章から選べます。YouTube は文字起こしを貼り付けて使います。"
            case .instruction:
                return "「レシピ」「要点」などのひな形をタップするか、欲しい情報を自分の言葉で入力します。"
            case .run:
                return "はじめは端末内の AI だけで処理します。抽出が終わったあとは、同じ画面で元の文章に追加質問もできます。"
            case .history:
                return "抽出結果は自動で保存されます。右上の履歴ボタンから過去のセッションを開いて再開できます。"
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .source, .instruction:
                return 26
            case .run:
                return 18
            case .history:
                return 22
            }
        }

        var padding: CGFloat {
            switch self {
            case .source, .instruction:
                return 4
            case .run:
                return 6
            case .history:
                return 8
            }
        }
    }

    private static let completedKey = "hasCompletedSpotlightTutorial"

    @Published private(set) var isPresented = false
    @Published private(set) var currentStep: Step = .source
    @Published private(set) var frames: [Step: CGRect] = [:]

    private let defaults: UserDefaults
    private var hasCheckedInitialLaunch = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasCompleted: Bool {
        defaults.bool(forKey: Self.completedKey)
    }

    var stepNumber: Int {
        currentStep.rawValue + 1
    }

    var totalSteps: Int {
        Step.allCases.count
    }

    var isFirstStep: Bool {
        currentStep == .source
    }

    var isLastStep: Bool {
        currentStep.rawValue == Step.allCases.count - 1
    }

    func startIfNeeded() {
        guard !hasCheckedInitialLaunch else { return }
        hasCheckedInitialLaunch = true
        guard !hasCompleted else { return }
        show()
    }

    func show() {
        currentStep = .source
        isPresented = true
    }

    func next() {
        guard isPresented else { return }
        if let nextStep = Step(rawValue: currentStep.rawValue + 1) {
            currentStep = nextStep
        } else {
            complete()
        }
    }

    func back() {
        guard isPresented, let previousStep = Step(rawValue: currentStep.rawValue - 1) else {
            return
        }
        currentStep = previousStep
    }

    func skip() {
        complete()
    }

    func complete() {
        isPresented = false
        defaults.set(true, forKey: Self.completedKey)
    }

    func updateFrame(_ frame: CGRect, for step: Step) {
        guard frame.width > 1, frame.height > 1 else { return }
        if frames[step] != frame {
            frames[step] = frame
        }
    }
}
