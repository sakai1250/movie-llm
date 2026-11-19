import Foundation

/// 映画ポスターを The Movie Database (TMDB) から探す。TMDB キーが未設定なら何もしない（プレースホルダー表示になる）。
actor PosterService {
    private struct Query {
        let text: String
        let year: Int?
    }

    private struct SearchResponse: Decodable {
        struct Result: Decodable {
            let posterPath: String?

            enum CodingKeys: String, CodingKey {
                case posterPath = "poster_path"
            }
        }

        let results: [Result]
    }

    static let imageBase = "https://image.tmdb.org/t/p/w342"
    private static let searchEndpoint = "https://api.themoviedb.org/3/search/movie"

    private let session: URLSession
    private let secrets: SecretStore
    private var found: [String: URL] = [:]
    private var notFound: Set<String> = []

    init(secrets: SecretStore, session: URLSession = .shared) {
        self.secrets = secrets
        self.session = session
    }

    func posterURL(for movie: MovieRecommendation) async -> URL? {
        // キー未設定のときは結果をキャッシュしない（あとからキーを入れたら取得できるように）。
        guard let apiKey = secrets.read(.tmdb), !apiKey.isEmpty else { return nil }
        let cacheKey = movie.id
        if let url = found[cacheKey] { return url }
        if notFound.contains(cacheKey) { return nil }

        let queries = [
            Query(text: movie.originalTitle, year: movie.year),
            Query(text: movie.title, year: movie.year),
            Query(text: movie.originalTitle, year: nil),
        ]
        for query in queries where !query.text.trimmed.isEmpty {
            if Task.isCancelled { return nil }
            if let path = await search(query, apiKey: apiKey),
               let url = URL(string: Self.imageBase + path) {
                found[cacheKey] = url
                return url
            }
        }
        notFound.insert(cacheKey)
        return nil
    }

    private func search(_ query: Query, apiKey: String) async -> String? {
        var items: [(String, String)] = [
            ("query", query.text),
            ("language", "ja-JP"),
            ("include_adult", "false"),
        ]
        if let year = query.year, year > 0 {
            items.append(("year", String(year)))
        }
        // v4 の読み取りアクセストークン（JWT）なら Bearer、v3 の API キーならクエリに付ける。
        let usesBearer = apiKey.hasPrefix("eyJ")
        if !usesBearer {
            items.append(("api_key", apiKey))
        }

        var components = URLComponents(string: Self.searchEndpoint)
        components?.percentEncodedQuery = items
            .map { name, value in
                let encoded = value.addingPercentEncoding(withAllowedCharacters: .urlQueryValueAllowed) ?? value
                return "\(name)=\(encoded)"
            }
            .joined(separator: "&")
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        if usesBearer {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(SearchResponse.self, from: data)
            return decoded.results.first(where: { $0.posterPath != nil })?.posterPath
        } catch {
            return nil
        }
    }
}
