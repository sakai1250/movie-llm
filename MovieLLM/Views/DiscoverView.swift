import SwiftUI

struct DiscoverView: View {
    @ObservedObject var viewModel: DiscoverViewModel
    @EnvironmentObject private var status: LLMStatus
    @EnvironmentObject private var watchlist: WatchlistStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                moodSection
                genreSection
                runtimeSection
                noteSection
                searchButton
                results
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("映画を探す")
    }

    // MARK: - 条件

    private var moodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("今の気分")
            FlowLayout {
                ForEach(Mood.allCases) { mood in
                    ChipButton(title: mood.rawValue, isSelected: viewModel.mood == mood) {
                        viewModel.mood = (viewModel.mood == mood) ? nil : mood
                    }
                }
            }
        }
    }

    private var genreSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("ジャンル（複数選べます）")
            FlowLayout {
                ForEach(DiscoverViewModel.genres, id: \.self) { genre in
                    ChipButton(title: genre, isSelected: viewModel.selectedGenres.contains(genre)) {
                        viewModel.toggleGenre(genre)
                    }
                }
            }
        }
    }

    private var runtimeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("上映時間")
            Picker("上映時間", selection: $viewModel.runtimeLimit) {
                ForEach(RuntimeLimit.allCases) { limit in
                    Text(limit.rawValue).tag(limit)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("ひとこと（任意）")
            TextField("例: 『パラサイト』が好き。誰かと一緒に観たい", text: $viewModel.note, axis: .vertical)
                .lineLimit(2...4)
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var searchButton: some View {
        VStack(spacing: 8) {
            Button {
                viewModel.search(excluding: watchlist.items.map(\.movie.title))
            } label: {
                HStack {
                    if viewModel.isLoading {
                        ProgressView().tint(.white)
                    }
                    Text(viewModel.isLoading ? "探しています…" : "おすすめを探す")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.isLoading || !status.isAvailable)

            if case let .unavailable(reason) = status.availability {
                Text("\(reason.title)。\(reason.guidance)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if viewModel.isLoading {
                Text("端末内のAIが考えています。10秒ほどかかることがあります。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - 結果

    @ViewBuilder
    private var results: some View {
        switch viewModel.phase {
        case .idle, .loading:
            EmptyView()
        case let .failed(message):
            ErrorBanner(message: message)
        case let .loaded(response):
            VStack(alignment: .leading, spacing: 14) {
                Text(response.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(response.recommendations) { movie in
                    RecommendationCard(movie: movie)
                }
                Text("端末内の小さなAIが選んでいます。実在しない作品や誤った情報が混ざることがあるので、気になる作品は確かめてください。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}
