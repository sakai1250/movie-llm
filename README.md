# シネマ相談（movie-llm）

Claude に映画の相談ができる iOS アプリです。気分に合う作品探し、似た映画の紹介、ネタバレなしの見どころ解説ができて、気になった作品はウォッチリストに溜められます。

SwiftUI 製で、iOS 17 以上が対象です。外部ライブラリは使っていません。

## 機能

| タブ | できること |
| --- | --- |
| 相談 | Claude とチャットします。返答は1文字ずつ流れて表示され、途中で止められます。作品名から「詳しく聞く」と、ここに質問が入ります。 |
| 探す | 気分・ジャンル・上映時間・ひとことを選ぶと、条件に合う映画を5本、理由つきで返します。ウォッチリストにある作品は除きます。 |
| ウォッチリスト | 「観たい」と「観た」を端末内に保存します。スワイプで削除や観た済みの切り替えができます。 |
| 設定 | Anthropic API キーの保存、モデル選択、接続テスト、ポスター用の TMDB キー（任意）。 |

## 動かし方

必要なもの: Xcode 16 以上、[XcodeGen](https://github.com/yonaskolb/XcodeGen)、Anthropic の API キー。

```bash
brew install xcodegen
xcodegen generate
open MovieLLM.xcodeproj
```

`.xcodeproj` は `project.yml` から生成するので、リポジトリには含めていません。実機で動かすときは、`project.yml` の `DEVELOPMENT_TEAM` に自分のチーム ID を入れ、必要なら `PRODUCT_BUNDLE_IDENTIFIER` も変えてください。

起動したら「設定」タブで API キー（[Anthropic Console](https://console.anthropic.com/settings/keys) で発行）を保存します。「接続テスト」で通信を確かめられます。

### ポスター画像（任意）

[TMDB](https://www.themoviedb.org/settings/api) の API キーを設定すると、おすすめにポスターが出ます。v3 の API キーも v4 の読み取りアクセストークンも使えます。キーがなければ、ポスターの場所にプレースホルダーを出します。送られるのは映画名と公開年だけです。

## 料金とモデル

利用料金は、設定した API キーの Anthropic アカウントに請求されます。標準は `claude-opus-5-5` です。設定で `claude-sonnet-5-5`、`claude-haiku-5-5` に切り替えられます。まず試すだけなら Haiku が安く済みます。

## 仕組み

Swift 用の公式 SDK がないため、`URLSession` で Messages API（`POST /v1/messages`）を直接呼んでいます。

- ストリーミング: `stream: true` の SSE を `URLSession.bytes` で読みます（`SSEParser`）。本文の差分（`text_delta`）と停止理由だけを取り出し、それ以外のイベントは読み飛ばします。
- 構造化出力: 「探す」は `output_config.format` に JSON スキーマ（`Prompts.recommendationSchema`）を渡し、5本の推薦を型どおりの JSON で受け取ります。スキーマと `MovieRecommendation` の項目が一致していることはユニットテストで確認しています。
- 推論の深さ: チャットは `effort: low`、おすすめは `medium` です。
- 拒否時の再実行: Opus と Sonnet では `fallbacks: "default"`（ベータ `server-side-fallback-2026-07-01`）を送り、安全分類器で止まった場合にサーバー側で別モデルへ回します。Haiku にはこの機能がないため送りません。それでも止まったときは、画面に理由を出します。
- API バージョン: `anthropic-version: 2026-10-21` です。この版では `temperature` などのサンプリング指定を送ると 400 になるため、送っていません。

```
MovieLLM/
├─ Models/        データ型、設定、ウォッチリスト、タブの切り替え
├─ Services/      Claude クライアント、SSE、プロンプト、キーチェーン、TMDB
├─ ViewModels/    チャットとおすすめの状態
└─ Views/         SwiftUI の画面
MovieLLMTests/    ユニットテスト
```

## セキュリティ上の注意

API キーはこの端末のキーチェーンにだけ保存し、Anthropic の API 以外には送りません。自分用に使うぶんにはこの形で足ります。

App Store などで不特定多数に配るときは、この構成のままにしないでください。利用者全員に自分の API キーを用意してもらうことになりますし、アプリにキーを埋め込むと取り出されます。配るなら、キーを持つ自前のサーバーをはさみ、アプリはそのサーバーだけを呼ぶ形にします。呼び出し口は `ClaudeClient` に集約してあるので、差し替えは `ClaudeServicing` の実装を替えるだけです。

「探す」では、ウォッチリストにある作品名を除外条件として Anthropic に送ります。

## テストと CI

```bash
xcodebuild test \
  -project MovieLLM.xcodeproj -scheme MovieLLM \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

ユニットテストは SSE の解釈、リクエストの組み立て、HTTP エラーの変換、構造化出力のスキーマ、ウォッチリストの保存、TMDB の検索を対象にしています。通信は `URLProtocol` のスタブに差し替えているので、API キーも通信も要りません。

GitHub Actions（`.github/workflows/ios.yml`）が、push のたびに macOS 上で XcodeGen、ビルド、テストを実行します。

## 今後の候補

- 会話履歴の保存
- 作品ごとの詳細画面と、星評価・メモ
- 返答の Markdown を見出しや箇条書きまで描画する
- 自前サーバー経由の呼び出し（配布向け）
