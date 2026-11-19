import Foundation

/// 映画のおすすめ1件。端末内モデルの出力（`GeneratedMovie`）から作り、ウォッチリストにも保存する。
struct MovieRecommendation: Codable, Identifiable, Hashable, Sendable {
    let title: String
    let originalTitle: String
    let year: Int
    let director: String
    let genres: [String]
    /// 分。不明なら 0。
    let runtimeMinutes: Int
    let reason: String

    var id: String {
        let key = originalTitle.trimmed.isEmpty ? title : originalTitle
        return "\(key.lowercased())#\(year)"
    }

    /// 「2010年 · クリストファー・ノーラン · 148分」の形式。
    var metaLine: String {
        var parts: [String] = []
        if year > 0 { parts.append("\(year)年") }
        if !director.trimmed.isEmpty { parts.append(director) }
        if runtimeMinutes > 0 { parts.append("\(runtimeMinutes)分") }
        return parts.joined(separator: " · ")
    }
}

struct RecommendationResponse: Equatable, Sendable {
    let summary: String
    let recommendations: [MovieRecommendation]

    /// タイトルが空のものと、同じ作品の重複（先頭だけ残す）を取り除く。
    func deduplicated() -> RecommendationResponse {
        var seen = Set<String>()
        let unique = recommendations.filter { movie in
            !movie.title.trimmed.isEmpty && seen.insert(movie.id).inserted
        }
        return RecommendationResponse(summary: summary, recommendations: unique)
    }
}
