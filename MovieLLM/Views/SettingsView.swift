import SwiftUI

struct SettingsView: View {
    var onReplayTutorial: (() -> Void)?

    @EnvironmentObject private var status: LLMStatus
    @EnvironmentObject private var ai: AISettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                AISettingsSection(settings: ai)
                if ai.engine == .onDevice {
                    modelSection
                }
                VideoSettingsSection(settings: ai)
                guideSection
                aboutSection
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
            .onAppear { status.refresh() }
        }
    }

    private var modelSection: some View {
        Section {
            switch status.availability {
            case .available:
                Label("利用できます", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            case let .unavailable(reason):
                VStack(alignment: .leading, spacing: 6) {
                    Label(reason.title, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(reason.guidance)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Apple Intelligence")
        }
    }

    private var guideSection: some View {
        Section("ガイド") {
            Button {
                dismiss()
                onReplayTutorial?()
            } label: {
                Label("使い方ガイドを表示", systemImage: "questionmark.circle")
            }
        }
    }

    private var aboutSection: some View {
        Section("このアプリについて") {
            LabeledContent("バージョン", value: Self.versionString)
            Text("分量や手順などの重要な情報は、元の動画やページでもあわせて確認してください。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }
}
