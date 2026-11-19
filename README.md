# シネマ相談（movie-llm）

端末内のローカル LLM に映画の相談ができる iOS アプリです。気分に合う作品探し、似た映画の紹介、ネタバレなしの見どころ解説ができて、気になった作品はウォッチリストに溜められます。

AI の処理はすべて iPhone の中で行います。Apple Intelligence の端末内モデルを、iOS 26 の Foundation Models フレームワークで呼んでいるので、API キーも通信も利用料金も要りません。会話の内容が端末の外に出ることもありません。

SwiftUI 製で、外部ライブラリは使っていません。

## 必要なもの

- iOS 26 以上で、Apple Intelligence に対応した端末（iPhone 15 Pro 以降など）。設定で Apple Intelligence をオンにしておきます。
- ビルドには Xcode 26 以上と [XcodeGen](https://github.com/yonaskolb/XcodeGen)。
- シミュレーターでも動きますが、動かす Mac が Apple Intelligence に対応していて、オンになっている必要があります。

端末が非対応・オフ・モデル準備中のときは、アプリが理由と対処を画面に出します。

## 機能

| タブ | できること |
| --- | --- |
| 相談 | ローカル LLM とチャットします。返答は流れるように表示され、途中で止められます。作品の「詳しく聞く」を押すと、ここに質問が入ります。 |
| 探す | 気分・ジャンル・上映時間・ひとことを選ぶと、条件に合う映画を5本、理由つきで返します。ウォッチリストにある作品は除きます。 |
| ウォッチリスト | 「観たい」と「観た」を端末内に保存します。スワイプで削除や観た済みの切り替えができます。 |
| 設定 | 端末内 AI の利用状況、ポスター用の TMDB キー（任意）。 |

## 動かし方

```bash
brew install xcodegen
xcodegen generate
open MovieLLM.xcodeproj
```

`.xcodeproj` は `project.yml` から生成するので、リポジトリには含めていません。実機で動かすときは、`project.yml` の `DEVELOPMENT_TEAM` に自分のチーム ID を入れ、必要なら `PRODUCT_BUNDLE_IDENTIFIER` も変えてください。

### ポスター画像（任意）

[TMDB](https://www.themoviedb.org/settings/api) の API キーを設定タブに入れると、おすすめにポスターが出ます。v3 の API キーも v4 の読み取りアクセストークンも使えます。このときだけ、映画名と公開年が TMDB に送られます。キーがなければ、ポスターの場所にプレースホルダーを出します。

## 端末内モデルの癖

Apple の端末内モデルは約30億パラメータと小さく、クラウドの大きなモデルのようには映画を知りません。使う前に次の点を知っておいてください。

- 実在しない作品や、誤った公開年・出演者を答えることがあります。ポスターが TMDB で見つかる作品は、実在の目安になります。
- 文脈の長さが入力と出力を合わせて約4,000トークンしかありません。会話が長くなると、古い発言から先に切り捨ててプロンプトにまとめ直します（`PromptBuilder`）。それでもあふれたら、履歴を短くして1回だけやり直します。
- 安全フィルタが映画の話に反応して、答えが止まることがあります。その場合は画面に理由を出します。

## 仕組み

- 会話: `LanguageModelSession.streamResponse` で返答を受け取ります。1回の要素は「ここまでの全文」なので、そのまま返答の文字列に置き換えています。履歴は自前でプロンプトにまとめ、リクエストごとに新しいセッションを使います。
- おすすめ: `@Generable` の型（`GeneratedRecommendations`）を `respond(to:generating:)` に渡し、5本の推薦を型どおりに受け取ります。JSON を自分で読み取る処理はありません。
- 利用可否: `SystemLanguageModel.default.availability` を、画面を開くたびに、また設定アプリから戻ったときにも取り直します（`LLMStatus`）。
- AI の呼び出しは `LocalLLM` プロトコルに集約してあります。ビューモデルはこれだけに依存するので、テストでは偽の実装に差し替えています。

```
MovieLLM/
├─ Models/        データ型、設定、ウォッチリスト、タブの切り替え
├─ Services/      LocalLLM と Apple 実装、プロンプト、キーチェーン、TMDB
├─ ViewModels/    チャットとおすすめの状態
└─ Views/         SwiftUI の画面
MovieLLMTests/    ユニットテスト
```

## テストと CI

```bash
xcodebuild test \
  -project MovieLLM.xcodeproj -scheme MovieLLM \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

ユニットテストは、履歴のプロンプト化、チャットの流れ（ストリーミング、停止、再送、文脈あふれ時のやり直し）、おすすめの検索、ウォッチリストの保存、TMDB の検索を対象にしています。AI の部分は偽の `LocalLLM` に差し替えているので、Apple Intelligence に対応していない環境でも動きます。

端末内モデルそのものの出力は、テストしていません。実機で試して確かめてください。

GitHub Actions（`.github/workflows/ios.yml`）が、push のたびに macOS 上で XcodeGen、ビルド、テストを実行します。

## 今後の候補

- TMDB の検索結果を候補にして、AI には選別と理由づけだけをさせる（実在しない作品を減らす）
- 会話履歴の保存
- 作品ごとの詳細画面と、星評価・メモ
- 返答の Markdown を見出しや箇条書きまで描画する
- iOS 26 未満やAI非対応の端末向けに、MLX Swift や Mac 上の Ollama へつなぐ実装を `LocalLLM` に足す
