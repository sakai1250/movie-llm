import Foundation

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
    動画の字幕・音声の文字起こし・Web ページの本文から、指定された情報だけを抽出してください。
    - 元の文章にある事実のみを使い、推測や外部知識で補わない。
    - 指示と無関係な雑談、あいさつ、感想、出演者や家族の反応、宣伝、チャンネル登録の案内は省く。
    - 音声認識による明らかな誤変換は、文脈から自然な表記に整える。
    - 日本語で簡潔に書く。見出しは【】、箇条書きは「・」、手順は「1.」を使い、Markdown の見出し（#）は使わない。
    """

    static let followUpSystem = """
    元の文章に関する質問へ日本語で簡潔に回答してください。
    元の文章にない事実を推測で補わず、確認できない場合はその旨を伝えてください。
    直前の回答は文脈の把握のみに使い、事実の根拠にはしないでください。
    """

    private static let pointingWords = "それ|これ|あれ|その|この|あの|そこ|ここ|そう"

    // The model tends to repeat the previous answer as if it were in the text,
    // so it only sees that answer when the question points back at it.
    static func followUpInstruction(question: String, previousAnswer: String) -> String {
        guard question.range(of: pointingWords, options: .regularExpression) != nil else {
            return """
            質問: \(question)
            元の文章を根拠に回答してください。
            """
        }
        return """
        直前の回答（「それ」などが何を指すかを知るためだけに使う。内容は誤っていることがある）:
        \(String(previousAnswer.prefix(300)))

        質問: \(question)
        本文を根拠に回答してください。
        """
    }

    // Long texts are searched part by part. Asking for quotes keeps a part with
    // no answer from turning into a note such as "駐車場はなし".
    static func followUpSection(instruction: String, transcript: String, index: Int, total: Int) -> String {
        """
        \(instruction)

        次は元の文章の一部（\(index)/\(total)）です。質問の答えになる文があれば、その文をそのまま書き写してください。なければ「なし」とだけ書いてください。

        本文:
        \(transcript)
        """
    }

    static func single(instruction: String, transcript: String) -> String {
        """
        指示: \(instruction)

        本文:
        \(transcript)
        """
    }

    static func section(instruction: String, transcript: String, index: Int, total: Int) -> String {
        """
        指示: \(instruction)

        次は元の文章の一部（\(index)/\(total)）です。指示に関係する情報だけを省略せず箇条書きのメモにしてください。該当する情報がなければ「なし」とだけ書いてください。

        本文:
        \(transcript)
        """
    }

    static func merge(instruction: String, notes: String) -> String {
        """
        指示: \(instruction)

        次は区間ごとに抽出したメモです。重複を除き、情報を落とさずに1つのメモへまとめ直してください。

        メモ:
        \(notes)
        """
    }

    static func compose(instruction: String, notes: String) -> String {
        """
        指示: \(instruction)

        次は区間ごとに抽出したメモです。重複を除き、元の順序を保って指示どおりの形に整えてください。

        メモ:
        \(notes)
        """
    }
}
