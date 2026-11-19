import SwiftUI

struct RecommendationCard: View {
    let movie: MovieRecommendation

    @EnvironmentObject private var watchlist: WatchlistStore
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                PosterView(movie: movie)
                    .frame(width: 88)
                VStack(alignment: .leading, spacing: 6) {
                    Text(movie.title)
                        .font(.headline)
                    if !movie.metaLine.isEmpty {
                        Text(movie.metaLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !movie.genres.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(movie.genres, id: \.self) { genre in
                                TagLabel(title: genre)
                            }
                        }
                    }
                    Text(movie.reason)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button {
                    watchlist.toggle(movie)
                } label: {
                    Label(
                        watchlist.contains(movie) ? "リスト済み" : "観たい",
                        systemImage: watchlist.contains(movie) ? "bookmark.fill" : "bookmark"
                    )
                }
                .buttonStyle(.bordered)

                Button {
                    router.ask(about: movie)
                } label: {
                    Label("詳しく聞く", systemImage: "bubble.left")
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
