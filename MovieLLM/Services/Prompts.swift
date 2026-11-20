import Foundation

/// 「何を取り出すか」のひな形。選ぶと指示の欄に入り、あとから自由に書き換えられる。
struct ExtractionPreset: Identifiable, Equatable {
    let title: String
    let instruction: String
    var id: String { title }

    static let all: [ExtractionPreset] = [
        ExtractionPreset(
            title: "レシピ",
            instruction: "レシピとして、材料（分量つき）、作り方の手順、コツ・注意点だけを抜き出して。感想や雑談、家族の反応、あいさつ、宣伝は入れないで。"
        ),
        ExtractionPreset(
            title: "要点",
            instruction: "動画の要点だけを箇条書きでまとめて。あいさつ、雑談、宣伝、チャンネル登録のお願いは除いて。"
        ),
        ExtractionPreset(
            title: "手順",
            instruction: "必要なものと、作業の手順を順番に抜き出して。つまずきやすい点や注意点があれば添えて。雑談や宣伝は除いて。"
        ),
        ExtractionPreset(
            title: "数字・固有名詞",
            instruction: "出てきた数字（金額・数量・日付など）と、固有名詞（人・商品・場所）だけを一覧にして。"
        ),
    ]
}

enum Prompts {
    static let system = """
    あなたは、動画の字幕・音声の文字起こし・Web ページの文章から、ユーザーが欲しい情報だけを取り出すアシスタントです。
    - 元の文章に書かれていることだけを使う。推測や知識で付け足さない。
    - 指示と関係ない部分は入れない。雑談、あいさつ、感想、家族や出演者の反応（「美味しい！」「夫が作ってくれました」など）、宣伝、チャンネル登録のお願いは捨てる。
    - 字幕や文字起こしは音声認識なので、誤変換がある。文脈から明らかなものは直して書く。
    - 日本語で、短く書く。見出しは【】で囲み、箇条書きは「・」、順番のあるものは「1.」を使う。Markdown の見出し（#）は使わない。
    """

    /// 元の文章が短く、1回で済む場合のプロンプト。
    static func single(instruction: String, transcript: String) -> String {
        """
        指示: \(instruction)

        本文:
        \(transcript)
        """
    }

    /// 長い文章を分けて読むときの、1区間ぶんのプロンプト。
    static func section(instruction: String, transcript: String, index: Int, total: Int) -> String {
        """
        指示: \(instruction)

        次は元の文章の一部（\(index)/\(total)）です。この部分から、指示に関係する情報だけを、省略せず箇条書きのメモにしてください。関係する情報がなければ「なし」とだけ書いてください。

        本文:
        \(transcript)
        """
    }

    /// 区間ごとのメモを1つにまとめ直す（メモが長いとき）。
    static func merge(instruction: String, notes: String) -> String {
        """
        指示: \(instruction)

        次は元の文章を区間ごとに読んだメモです。重複をなくし、情報を落とさずに、1つのメモにまとめ直してください。

        メモ:
        \(notes)
        """
    }

    /// メモから、ユーザーに見せる最終の形を作る。
    static func compose(instruction: String, notes: String) -> String {
        """
        指示: \(instruction)

        次は元の文章を区間ごとに読んだメモです。重複をなくし、元の文章に出てきた順番を保って、指示どおりの形に整えてください。

        メモ:
        \(notes)
        """
    }
}
