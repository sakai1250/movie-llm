import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: ExtractViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showClearAllDialog = false

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.history.isEmpty {
                    ContentUnavailableView(
                        "履歴はありません",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("抽出が完了すると自動で保存され、あとから再開できます。")
                    )
                } else {
                    sessionList
                }
            }
            .navigationTitle("履歴")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !viewModel.history.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("すべて削除", role: .destructive) {
                            showClearAllDialog = true
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
            .confirmationDialog(
                "すべての履歴を削除しますか？",
                isPresented: $showClearAllDialog,
                titleVisibility: .visible
            ) {
                Button("すべて削除", role: .destructive) {
                    viewModel.clearHistory()
                }
            } message: {
                Text("保存されたセッションは元に戻せません。")
            }
        }
    }

    private var sessionList: some View {
        List {
            ForEach(viewModel.history) { session in
                Button {
                    viewModel.resume(session)
                    dismiss()
                } label: {
                    sessionRow(session)
                }
                .tint(.primary)
            }
            .onDelete { offsets in
                viewModel.deleteSessions(at: offsets)
            }
        }
    }

    private func sessionRow(_ session: SavedSession) -> some View {
        let isActive = viewModel.currentSessionID == session.id
        let turnCount = session.messages.filter { $0.role == .assistant }.count

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(session.title)
                    .font(.headline)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isActive {
                    Text("表示中")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
            }

            if !session.previewText.isEmpty {
                Text(session.previewText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Text(session.updatedAt.formatted(date: .abbreviated, time: .shortened))
                if turnCount > 1 {
                    Text("・")
                    Text("回答 \(turnCount)件")
                }
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
