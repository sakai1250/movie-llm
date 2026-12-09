import SwiftUI

struct ExtractResultView: View {
    @ObservedObject var viewModel: ExtractViewModel

    var body: some View {
        if !viewModel.result.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("結果")
                    .font(.headline)
                Text(viewModel.result)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("分量や手順は、元の動画やページでも確認してください。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .sectionCard()
        }
    }
}
