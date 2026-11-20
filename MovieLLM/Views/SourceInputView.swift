import PhotosUI
import SwiftUI

/// 何から取り出すか（URL・動画/音声ファイル・貼り付け）を選ぶ部分。
struct SourceInputView: View {
    @ObservedObject var viewModel: ExtractViewModel
    var focused: FocusState<Bool>.Binding

    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var importError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("取り出す元").font(.headline)
            urlRow
            Text("YouTube は字幕を自動で取得します。それ以外の URL は、ページの本文を読み取ります。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            fileRow
            if let name = viewModel.attachedFileName { attachedFile(name) }
            if let importError {
                Label(importError, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            pasteDisclosure
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: ImportedFiles.allowedTypes) { result in
            handleFile(result)
        }
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onChange(of: viewModel.urlText) { _, text in
            // URL を入れ直したら、前に選んだファイルは外す。
            if !text.isEmpty { viewModel.removeFile() }
        }
    }

    private var urlRow: some View {
        HStack {
            TextField("動画や記事の URL", text: $viewModel.urlText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused(focused)
                .textFieldStyle(.roundedBorder)
            PasteButton(payloadType: String.self) { strings in
                if let text = strings.first { viewModel.urlText = text.trimmed }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.capsule)
        }
    }

    private var fileRow: some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $photoItem, matching: .videos) {
                Label("写真から動画", systemImage: "photo.on.rectangle")
            }
            Button { showFileImporter = true } label: {
                Label("ファイルを選ぶ", systemImage: "folder")
            }
        }
        .buttonStyle(.bordered)
        .font(.subheadline)
    }

    private func attachedFile(_ name: String) -> some View {
        HStack {
            Image(systemName: "waveform")
            Text(name).lineLimit(1).truncationMode(.middle)
            Spacer()
            Button { viewModel.removeFile() } label: { Image(systemName: "xmark.circle.fill") }
                .accessibilityLabel("ファイルを外す")
        }
        .font(.subheadline)
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }

    private var pasteDisclosure: some View {
        DisclosureGroup("文章を自分で貼り付ける", isExpanded: $viewModel.showPasteField) {
            VStack(alignment: .leading, spacing: 6) {
                TextEditor(text: $viewModel.pastedText)
                    .frame(minHeight: 120, maxHeight: 200)
                    .padding(4)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                    .focused(focused)
                Text("字幕や記事の本文を入れます。ここに入れると、URL やファイルより優先して使います。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 6)
        }
        .font(.subheadline)
    }

    // MARK: - 取り込み

    private func handleFile(_ result: Result<URL, Error>) {
        importError = nil
        do {
            let original = try result.get()
            viewModel.attach(file: try ImportedFiles.importSecurityScoped(original), displayName: original.lastPathComponent)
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
