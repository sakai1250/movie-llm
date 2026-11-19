import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var settings: SettingsStore

    @State private var apiKeyInput = ""
    @State private var tmdbKeyInput = ""
    @State private var saveError: String?
    @State private var connection: ConnectionState = .idle

    private enum ConnectionState: Equatable {
        case idle
        case testing
        case success
        case failure(String)
    }

    var body: some View {
        Form {
            apiKeySection
            modelSection
            posterSection
            aboutSection
        }
        .navigationTitle("設定")
        .alert("保存できませんでした", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    // MARK: - Claude API キー

    private var apiKeySection: some View {
        Section {
            if settings.hasAPIKey {
                Label("APIキーは保存済みです", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Button {
                    Task { await testConnection() }
                } label: {
                    HStack {
                        Text("接続テスト")
                        Spacer()
                        connectionIndicator
                    }
                }
                .disabled(connection == .testing)
                Button("APIキーを削除", role: .destructive) {
                    settings.deleteAPIKey()
                    connection = .idle
                }
            } else {
                SecureField("sk-ant-...", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("保存") {
                    do {
                        try settings.saveAPIKey(apiKeyInput)
                        apiKeyInput = ""
                    } catch {
                        saveError = error.localizedDescription
                    }
                }
                .disabled(apiKeyInput.trimmed.isEmpty)
            }
            if case let .failure(message) = connection {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Anthropic APIキー")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("キーはこの端末のキーチェーンにだけ保存され、Anthropic の API 以外には送信されません。利用料金はあなたの Anthropic アカウントに請求されます。")
                if let url = URL(string: "https://console.anthropic.com/settings/keys") {
                    Link("APIキーを取得する（Anthropic Console）", destination: url)
                }
            }
        }
    }

    @ViewBuilder
    private var connectionIndicator: some View {
        switch connection {
        case .idle:
            EmptyView()
        case .testing:
            ProgressView()
        case .success:
            Label("接続できました", systemImage: "checkmark.circle.fill")
                .labelStyle(.titleAndIcon)
                .font(.footnote)
                .foregroundStyle(.green)
        case .failure:
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }

    // MARK: - モデル

    private var modelSection: some View {
        Section {
            Picker("モデル", selection: $settings.model) {
                ForEach(ClaudeModel.allCases) { model in
                    Text(model.displayName).tag(model)
                }
            }
            Text(settings.model.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("使うモデル")
        } footer: {
            Text("モデルによって利用料金が変わります。まず Haiku で試すと安く済みます。")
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
                Text("The Movie Database (TMDB) のキーを入れると、おすすめにポスターが表示されます。映画名と公開年が TMDB に送られます。")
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
            Text("AIの回答には誤りが含まれることがあります。映画の公開年・出演者・配信状況などは、必要に応じて公式情報でご確認ください。")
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

    // MARK: - 接続テスト

    private func testConnection() async {
        connection = .testing
        let request = ClaudeRequest(
            model: settings.model,
            system: "ユーザーのメッセージに「OK」とだけ返してください。",
            turns: [ChatTurn(role: .user, text: "接続テストです。")],
            maxTokens: 512,
            effort: .low
        )
        do {
            _ = try await container.claude.complete(request)
            connection = .success
        } catch {
            connection = .failure(error.localizedDescription)
        }
    }
}
