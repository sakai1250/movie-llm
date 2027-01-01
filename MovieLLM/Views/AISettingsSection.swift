import SwiftUI

/// Chooses the AI and manages the user's Claude API key.
struct AISettingsSection: View {
    @ObservedObject var settings: AISettings

    private enum Check: Equatable {
        case idle, running, success
        case failure(String)
    }

    @State private var keyInput = ""
    @State private var keyError: String?
    @State private var check: Check = .idle
    @State private var showConsent = false

    private static let consoleURL = URL(string: "https://platform.claude.com/settings/keys")!
    private static let privacyURL = URL(string: "https://www.anthropic.com/legal/privacy")!

    var body: some View {
        Section {
            Picker("使う AI", selection: engineSelection) {
                ForEach(AIEngine.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("使う AI")
        } footer: {
            Text(settings.engine == .claude
                ? "元の文章、指示、質問、直前の回答の一部を Anthropic に送信します。履歴から再開した文章も、質問すると送信されます。"
                : "文章の整理はすべて端末内で処理され、外部には送信されません。Web ページの URL を入力したときは、そのページを読み込みます。")
        }
        .alert("文章を Anthropic に送信しますか？", isPresented: $showConsent) {
            Button("同意して使う") { settings.engine = .claude }
            Button("やめる", role: .cancel) {}
        } message: {
            Text("「ぬき出す」や質問のたびに、元の文章（文字起こし、Web ページの本文、貼り付けた文章）、指示、質問、直前の回答の一部を、Claude を提供する Anthropic 社に送信します。料金は、あなたの Claude API アカウントに請求されます。「端末内」に戻すと送信は止まります。")
        }

        if settings.engine == .claude || settings.hasAPIKey {
            claudeSection
        }
    }

    private var engineSelection: Binding<AIEngine> {
        Binding(
            get: { settings.engine },
            set: { engine in
                if engine == .claude, settings.engine != .claude {
                    showConsent = true
                } else {
                    settings.engine = engine
                }
            }
        )
    }

    private var claudeSection: some View {
        Section {
            if settings.hasAPIKey {
                savedKeyRows
            } else {
                SecureField("sk-ant-…", text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Claude の API キー")
                Button("保存", action: saveKey)
                    .disabled(keyInput.trimmed.isEmpty)
                if let keyError {
                    Text(keyError).font(.footnote).foregroundStyle(.orange)
                }
            }
        } header: {
            Text("Claude")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("従量課金の API キーが必要です。Claude Pro / Max の契約だけでは使えません。キーはこの端末のキーチェーンに保存し、Anthropic との通信にだけ使います。")
                Link("API キーを作る（Claude Console）", destination: Self.consoleURL)
                Link("Anthropic のプライバシーポリシー", destination: Self.privacyURL)
            }
            .font(.footnote)
        }
    }

    @ViewBuilder
    private var savedKeyRows: some View {
        Picker("モデル", selection: $settings.model) {
            ForEach(ClaudeModel.allCases) { Text($0.displayName).tag($0) }
        }
        .onChange(of: settings.model) { _, _ in check = .idle }

        Button(action: runCheck) {
            HStack {
                Text("接続を確認")
                Spacer()
                switch check {
                case .running: ProgressView()
                case .success: Label("使えます", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .idle, .failure: EmptyView()
                }
            }
        }
        .disabled(check == .running)
        if case let .failure(message) = check {
            Text(message).font(.footnote).foregroundStyle(.orange)
        }

        Button("API キーを削除", role: .destructive) {
            settings.deleteKey()
            check = .idle
        }
    }

    private func saveKey() {
        guard AISettings.isPlausibleKey(keyInput) else {
            keyError = "「sk-ant-」で始まるキーを、そのまま貼り付けてください。"
            return
        }
        do {
            try settings.saveKey(keyInput)
            keyInput = ""
            keyError = nil
        } catch {
            keyError = error.localizedDescription
        }
    }

    private func runCheck() {
        let claude = settings.claude
        check = .running
        Task {
            do {
                try await claude.checkConnection()
                finishCheck(.success, for: claude)
            } catch {
                finishCheck(.failure(error.localizedDescription), for: claude)
            }
        }
    }

    /// Ignores a result that belongs to a model or key that is no longer selected.
    private func finishCheck(_ result: Check, for claude: ClaudeLLM) {
        guard settings.hasAPIKey, settings.model == claude.model else { return }
        check = result
    }
}
