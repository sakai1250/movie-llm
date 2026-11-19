import Foundation

/// 端末内モデルは小さいので、指示は短く具体的にする。
enum Prompts {
    // MARK: - チャット

    static let chatSystem = """
    あなたは映画に詳しいコンシェルジュ「シネマ」です。日本語で、短く親しみやすく答えます。
    - 作品名は『』で囲み、公開年と、観たくなる理由を1文添えます。
    - 求められない限り、ネタバレはしません。
    - 自信のない作品名・公開年・出演者は挙げません。知らないときは「分かりません」と答えます。
    - 映画と関係のない質問には、短く答えて映画の話題に戻します。
    """

    static let chatStarters: [String] = [
        "今夜、気分転換になる映画を教えて",
        "『インセプション』みたいな映画はある？",
        "ネタバレなしで『ショーシャンクの空に』の見どころを教えて",
        "デートで観るのにちょうどいい映画は？",
    ]

    // MARK: - おすすめ

    static let discoverSystem = """
    あなたは映画コンシェルジュです。ユーザーの条件に合う映画を選びます。
    - 実在し、内容をよく知っている作品だけを選びます。
    - 邦題と原題を書きます。
    - 理由はネタバレなしで2文以内にします。
    - 「除外する作品」は選びません。
    """

    /// 除外リストに入れる作品数の上限（端末内モデルの文脈は短いので増やしすぎない）。
    static let maxExcludedTitles = 15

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
        let trimmedNote = String(note.trimmed.prefix(200))
        if !trimmedNote.isEmpty {
            lines.append("- 補足: \(trimmedNote)")
        }
        let excluded = Array(titles.prefix(maxExcludedTitles))
        if !excluded.isEmpty {
            lines.append("- 除外する作品（すでにリストにあるもの）: \(excluded.joined(separator: "、"))")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - 個別の作品について聞く

    static func askAbout(_ movie: MovieRecommendation) -> String {
        "『\(movie.title)』（\(movie.year)年）について、ネタバレなしで見どころと、どんな人に向いているかを教えてください。"
    }
}
