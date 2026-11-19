import SwiftUI

struct WatchlistView: View {
    @EnvironmentObject private var watchlist: WatchlistStore
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        Group {
            if watchlist.items.isEmpty {
                ContentUnavailableView(
                    "ウォッチリストは空です",
                    systemImage: "bookmark",
                    description: Text("「探す」タブで気になった映画の「観たい」を押すと、ここに溜まります。")
                )
            } else {
                list
            }
        }
        .navigationTitle("ウォッチリスト")
    }

    private var list: some View {
        List {
            if !watchlist.toWatch.isEmpty {
                Section("観たい") {
                    ForEach(watchlist.toWatch) { row(for: $0) }
                }
            }
            if !watchlist.watched.isEmpty {
                Section("観た") {
                    ForEach(watchlist.watched) { row(for: $0) }
                }
            }
        }
    }

    private func row(for item: WatchlistItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PosterView(movie: item.movie)
                .frame(width: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.movie.title)
                    .font(.headline)
                if !item.movie.metaLine.isEmpty {
                    Text(item.movie.metaLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(item.movie.reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                watchlist.remove(id: item.id)
            } label: {
                Label("削除", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                watchlist.toggleWatched(id: item.id)
            } label: {
                Label(item.watched ? "観たいに戻す" : "観た", systemImage: item.watched ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(item.watched ? .gray : .green)
        }
        .contextMenu {
            Button {
                router.ask(about: item.movie)
            } label: {
                Label("チャットで詳しく聞く", systemImage: "bubble.left")
            }
        }
    }
}
