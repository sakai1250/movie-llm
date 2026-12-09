import PhotosUI
import SwiftUI

struct SourceInputView: View {
    @ObservedObject var viewModel: ExtractViewModel
    var focused: FocusState<Bool>.Binding

    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var importError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("取り出す元")
                .font(.headline)

            Picker("入力方法", selection: $viewModel.inputKind) {
                ForEach(ExtractViewModel.InputKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            switch viewModel.inputKind {
            case .url: urlInput
            case .file: fileInput
            case .text: textInput
            }

            if let importError {
                Label(importError, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .sectionCard()
        .disabled(viewModel.isRunning)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: ImportedFiles.allowedTypes,
            onCompletion: handleFile
        )
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onChange(of: viewModel.inputKind) { _, _ in importError = nil }
    }

    private var urlInput: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("YouTube や記事の URL", text: $viewModel.urlText)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused(focused)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel("動画や記事の URL")

                if !viewModel.urlText.isEmpty {
                    Button {
                        viewModel.urlText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("URL を消去")
                }

                PasteButton(payloadType: String.self) { strings in
                    if let text = strings.first {
                        viewModel.urlText = text.trimmed
                    }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("URL を貼り付け")
            }

            if !viewModel.urlText.trimmed.isEmpty && viewModel.source == nil {
                Label("URL を確認してください。", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            } else {
                Text("YouTube は字幕を取得し、その他の URL はページ本文を読み取ります。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var fileInput: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $photoItem, matching: .videos) {
                    Label("写真から動画", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                Button {
                    showFileImporter = true
                } label: {
                    Label("ファイルを選ぶ", systemImage: "folder")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .font(.subheadline)

            if let name = viewModel.attachedFileName {
                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .foregroundStyle(.secondary)
                    Text(name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Button {
                        viewModel.removeFile()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("ファイルを外す")
                }
                .font(.subheadline)
                .padding(12)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            } else {
                Text("端末に保存した動画または音声を選びます。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var textInput: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $viewModel.pastedText)
                .frame(minHeight: 160)
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .focused(focused)
                .accessibilityLabel("字幕や記事の本文")

            Text("字幕や記事の本文を貼り付けてください。端末内で処理されます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func handleFile(_ result: Result<URL, Error>) {
        importError = nil
        do {
            let original = try result.get()
            let imported = try ImportedFiles.importSecurityScoped(original)
            viewModel.attach(file: imported, displayName: original.lastPathComponent)
        } catch {
            importError = "ファイルを読み込めませんでした。"
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        importError = nil
        Task {
            defer { photoItem = nil }
            do {
                guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                    importError = "動画を読み込めませんでした。"
                    return
                }
                viewModel.attach(file: movie.url, displayName: "写真から選んだ動画")
            } catch {
                importError = "動画を読み込めませんでした。"
            }
        }
    }
}
