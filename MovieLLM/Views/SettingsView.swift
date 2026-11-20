import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var status: LLMStatus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                aiSection
                aboutSection
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完了") { dismiss() } }
            }
            .onAppear { status.refresh() }
        }
    }

    private var aiSection: some View {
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
            Text("端末内のAI（Apple Intelligence）")
        } footer: {
            Text("字幕の整理は、この端末の中で動くAIが行います。字幕の内容は外部に送られず、料金もかかりません。字幕の取得のときだけ、YouTube に動画の ID を送ります。")
        }
    }

    private var aboutSection: some View {
        Section("このアプリについて") {
            LabeledContent("バージョン", value: Self.versionString)
            Text("端末内のAIは小さいため、字幕にない内容を足したり、分量を取り違えたりすることがあります。大事な情報は元の動画で確かめてください。")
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
