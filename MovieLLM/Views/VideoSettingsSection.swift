import SwiftUI

/// Manages the user's Gemini API key, which lets Gemini read YouTube videos.
struct VideoSettingsSection: View {
    @ObservedObject var settings: AISettings

    private enum Check: Equatable {
        case idle, running, success
        case failure(String)
    }

    @State private var keyInput = ""
    @State private var keyError: String?
    @State private var check: Check = .idle
    @State private var showConsent = false

    private static let keysURL = URL(string: "https://aistudio.google.com/apikey")!
    private static let termsURL = URL(string: "https://ai.google.dev/gemini-api/terms")!
    private static let privacyURL = URL(string: "https://policies.google.com/privacy")!

    var body: some View {
        Section {
            if settings.hasVideoKey {
                savedKeyRows
            } else {
                SecureField("Gemini の API キー", text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Gemini の API キー")
                Button("保存", action: confirmKey)
                    .disabled(keyInput.trimmed.isEmpty)
                if let keyError {
                    Text(keyError).font(.footnote).foregroundStyle(.orange)
                }
            }
        } header: {
            Text("YouTube の動画（Gemini）")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("キーを保存すると、文字起こしがない YouTube 動画も Google の Gemini に読み取らせて使えます。読み取るたびに、動画の URL を Google に送信します。公開されている動画だけが対象です。Gemini API を使えるのは 18 歳以上の方だけです。キーはこの端末のキーチェーンに保存し、Google との通信にだけ使います。")
                Link("API キーを作る（Google AI Studio）", destination: Self.keysURL)
                Link("Gemini API の利用規約", destination: Self.termsURL)
                Link("Google のプライバシーポリシー", destination: Self.privacyURL)
            }
            .font(.footnote)
        }
        .alert("動画の URL を Google に送信しますか？", isPresented: $showConsent) {
            Button("18 歳以上で、同意して保存", action: saveKey)
            Button("やめる", role: .cancel) {}
        } message: {
            Text("YouTube の URL で「ぬき出す」を押すたびに、その動画の URL を、Gemini を提供する Google に送信します。Google が動画を読み取り、内容を文章にして返します。料金がかかる場合は、あなたの Gemini API アカウントに請求されます。無料枠では、送った内容が Google の製品改善に使われることがあります。キーを削除すると送信は止まります。")
        }
    }

    @ViewBuilder
    private var savedKeyRows: some View {
        Picker("モデル", selection: $settings.videoModel) {
            ForEach(GeminiModel.allCases) { Text($0.displayName).tag($0) }
        }
        .onChange(of: settings.videoModel) { _, _ in check = .idle }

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
            settings.deleteVideoKey()
            check = .idle
        }
    }

    private func confirmKey() {
        guard AISettings.isPlausibleVideoKey(keyInput) else {
            keyError = "Google AI Studio で作った Gemini の API キーを、そのまま貼り付けてください。"
            return
        }
        keyError = nil
        showConsent = true
    }

    private func saveKey() {
        do {
            try settings.saveVideoKey(keyInput)
            keyInput = ""
            keyError = nil
        } catch {
            keyError = error.localizedDescription
        }
    }

    private func runCheck() {
        let reader = settings.videoReader
        check = .running
        Task {
            do {
                try await reader.checkConnection()
                finishCheck(.success, for: reader)
            } catch {
                finishCheck(.failure(error.localizedDescription), for: reader)
            }
        }
    }

    /// Ignores a result that belongs to a model or key that is no longer selected.
    private func finishCheck(_ result: Check, for reader: GeminiVideoReader) {
        let current = settings.videoReader
        guard current.apiKey == reader.apiKey, current.model == reader.model, current.isReady else { return }
        check = result
    }
}
