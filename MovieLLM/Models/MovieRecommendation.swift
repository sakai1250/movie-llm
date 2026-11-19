import Foundation

/// LLM が返す映画のおすすめ1件。JSON スキーマ（`Prompts.recommendationSchema`）と同じ形。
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

struct RecommendationResponse: Codable, Sendable {
    let summary: String
    let recommendations: [MovieRecommendation]
}

extension RecommendationResponse {
    /// モデルの出力テキストから結果を取り出す。
    /// 構造化出力なら全体が JSON だが、念のため前後に余分な文字があっても最初の `{` から最後の `}` までを試す。
    static func decode(from text: String) throws -> RecommendationResponse {
        let decoder = JSONDecoder()
        var decoded: RecommendationResponse?

        if let data = text.data(using: .utf8) {
            decoded = try? decoder.decode(RecommendationResponse.self, from: data)
        }
        if decoded == nil,
           let start = text.firstIndex(of: "{"),
           let end = text.lastIndex(of: "}"),
           start < end,
           let data = String(text[start...end]).data(using: .utf8) {
            decoded = try? decoder.decode(RecommendationResponse.self, from: data)
        }
        guard let result = decoded else { throw ClaudeError.decoding }

        // 同じ作品が重複したら先頭だけ残す。
        var seen = Set<String>()
        let unique = result.recommendations.filter { seen.insert($0.id).inserted }
        return RecommendationResponse(summary: result.summary, recommendations: unique)
    }
}
