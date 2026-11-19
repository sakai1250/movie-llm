import SwiftUI

/// 映画のポスター。TMDB キーがない・見つからないときはプレースホルダーを出す。
struct PosterView: View {
    let movie: MovieRecommendation

    @EnvironmentObject private var container: AppContainer
    @State private var url: URL?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(.systemGray4), Color(.systemGray5)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "film")
                .font(.title2)
                .foregroundStyle(.secondary)
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
        .task(id: movie.id) {
            url = await container.posters.posterURL(for: movie)
        }
    }
}
