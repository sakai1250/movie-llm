import Foundation

enum Prompts {
    // MARK: - チャット

    static let chatSystem = """
    あなたは映画に詳しい親切なコンシェルジュ「シネマ」です。ユーザーが次に観る映画を決めたり、作品への理解を深めたりするのを手伝います。

    - 日本語で、会話のように簡潔に答えてください。長い前置きや定型のあいさつは不要です。
    - 作品を挙げるときは『邦題』（公開年・監督）の形で書き、観たくなる理由を1〜2文で添えてください。
    - ユーザーが求めない限りネタバレはしません。結末や重要な展開に触れる場合は、先に「ネタバレあり」と断ってください。
    - 実在しない作品や、自信のない情報（公開年・出演者・受賞歴など）を断言しないでください。不確かなときは「確かではありません」と伝えます。
    - 配信状況は頻繁に変わるため、「今どこで観られるか」は保証できないと伝え、確認を促してください。
    - 映画に関係のない話題には、短く答えたうえで映画の話に戻してかまいません。
    """

    static let chatStarters: [String] = [
        "今夜、気分転換になる映画を教えて",
        "『インセプション』みたいな映画はある？",
        "ネタバレなしで『ショーシャンクの空に』の見どころを教えて",
        "デートで観るのにちょうどいい映画は？",
    ]

    // MARK: - おすすめ（構造化出力）

    static let discoverSystem = """
    あなたは映画コンシェルジュです。ユーザーの条件に合う映画をちょうど5本選び、指定された JSON 形式で返してください。

    - 実在する作品だけを選びます。確信が持てない作品は選ばないでください。
    - title は日本で一般的な邦題、originalTitle は原題です（邦画は日本語タイトルのままで構いません）。
    - year は初公開年（西暦の整数）、director は代表的な監督名、runtimeMinutes は分単位の整数です（不明なら 0）。
    - genres は日本語で1〜3個にしてください。
    - reason は2文以内で、ネタバレなしに、なぜこの条件に合うのかを書いてください。
    - 「除外する作品」に挙がっている作品は選ばないでください。
    - summary には、今回の選び方の方針を1文で書いてください。
    """

    static func discoverUserPrompt(
        mood: String?,
        genres: [String],
        runtimeLimit: String?,
        note: String,
        excluding titles: [String]
    ) -> String {
        var lines = ["次の条件で、いま観るのにおすすめの映画を5本選んでください。"]
        lines.append("- 今の気分: \(mood ?? "指定なし")")
        lines.append("- 好きなジャンル: \(genres.isEmpty ? "指定なし" : genres.joined(separator: "、"))")
        lines.append("- 上映時間: \(runtimeLimit ?? "指定なし")")
        let trimmedNote = note.trimmed
        if !trimmedNote.isEmpty {
            lines.append("- 補足: \(trimmedNote)")
        }
        if !titles.isEmpty {
            lines.append("- 除外する作品（すでにリストにあるもの）: \(titles.joined(separator: "、"))")
        }
        return lines.joined(separator: "\n")
    }

    /// `RecommendationResponse` と同じ形の JSON スキーマ。
    /// 構造化出力では全オブジェクトに `additionalProperties: false` が必要で、数値や文字数の制約は使えない。
    static let recommendationSchema: [String: Any] = {
        let stringType: [String: Any] = ["type": "string"]
        let integerType: [String: Any] = ["type": "integer"]
        let stringArray: [String: Any] = ["type": "array", "items": stringType]

        let movieProperties: [String: Any] = [
            "title": stringType,
            "originalTitle": stringType,
            "year": integerType,
            "director": stringType,
            "genres": stringArray,
            "runtimeMinutes": integerType,
            "reason": stringType,
        ]
        let movie: [String: Any] = [
            "type": "object",
            "properties": movieProperties,
            "required": ["title", "originalTitle", "year", "director", "genres", "runtimeMinutes", "reason"],
            "additionalProperties": false,
        ]

        let rootProperties: [String: Any] = [
            "summary": stringType,
            "recommendations": ["type": "array", "items": movie] as [String: Any],
        ]
        return [
            "type": "object",
            "properties": rootProperties,
            "required": ["summary", "recommendations"],
            "additionalProperties": false,
        ]
    }()

    // MARK: - 個別の作品について聞く

    static func askAbout(_ movie: MovieRecommendation) -> String {
        "『\(movie.title)』（\(movie.year)年）について、ネタバレなしで見どころと、どんな人に向いているかを教えてください。"
    }
}
