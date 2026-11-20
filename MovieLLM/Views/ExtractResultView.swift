import SwiftUI

/// 抽出した結果。生成中も、ここまでの全文を流れるように表示する。
struct ExtractResultView: View {
    @ObservedObject var viewModel: ExtractViewModel

    var body: some View {
        if !viewModel.result.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("結果").font(.headline)
                    Spacer()
                    if viewModel.phase == .done {
                        Button {
                            UIPasteboard.general.string = viewModel.result
                        } label: {
                            Label("コピー", systemImage: "doc.on.doc")
                        }
                        ShareLink(item: viewModel.result) {
                            Label("共有", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                .labelStyle(.iconOnly)

                if let title = viewModel.sourceTitle {
                    Text(title).font(.footnote).foregroundStyle(.secondary)
                }
                Text(Markdown.attributed(viewModel.result))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))

                Text("端末内のAIが元の文章から取り出しています。分量や手順は、元の動画やページでも確かめてください。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
