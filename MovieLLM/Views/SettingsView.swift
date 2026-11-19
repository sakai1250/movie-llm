import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var status: LLMStatus

    @State private var tmdbKeyInput = ""
    @State private var saveError: String?

    var body: some View {
        Form {
            aiSection
            posterSection
            aboutSection
        }
        .navigationTitle("設定")
        .onAppear { status.refresh() }
        .alert("保存できませんでした", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    // MARK: - 端末内 AI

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
            Text("相談とおすすめは、この端末の中で動くAIが処理します。会話の内容は外部に送られず、通信も料金もかかりません。")
        }
    }

    // MARK: - TMDB

    private var posterSection: some View {
        Section {
            if settings.hasTMDBKey {
                Label("TMDBキーは保存済みです", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Button("TMDBキーを削除", role: .destructive) {
                    settings.deleteTMDBKey()
                }
            } else {
                SecureField("TMDB の API キー", text: $tmdbKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("保存") {
                    do {
                        try settings.saveTMDBKey(tmdbKeyInput)
                        tmdbKeyInput = ""
                    } catch {
                        saveError = error.localizedDescription
                    }
                }
                .disabled(tmdbKeyInput.trimmed.isEmpty)
            }
        } header: {
            Text("ポスター画像（任意）")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("The Movie Database (TMDB) のキーを入れると、おすすめにポスターが表示されます。ポスターが出る作品は TMDB に載っているので、実在の確認にも使えます。このときだけ、映画名と公開年が TMDB に送られます。")
                Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                if let url = URL(string: "https://www.themoviedb.org/settings/api") {
                    Link("TMDBのAPIキーを取得する", destination: url)
                }
            }
        }
    }

    // MARK: - このアプリについて

    private var aboutSection: some View {
        Section("このアプリについて") {
            LabeledContent("バージョン", value: Self.versionString)
            Text("端末内のAIは小さいため、実在しない作品や誤った公開年・出演者を答えることがあります。大事な情報は公式の情報で確かめてください。")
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
