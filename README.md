# 動画ぬき出し（movie-llm）

YouTube などの動画から、必要な情報だけを取り出す iOS アプリです。

たとえばレシピ動画なら、「夫が作ってくれました」「美味しい！」のような雑談や感想、家族の反応、宣伝を捨てて、材料・分量・手順・コツだけを残します。取り出す内容は、ひな形（レシピ・要点・手順・数字と固有名詞）から選ぶか、自分の言葉で指示できます。

字幕の整理は、すべて iPhone の中で行います。Apple Intelligence の端末内モデルを、iOS 26 の Foundation Models フレームワークで呼ぶので、API キーも利用料金も要りません。字幕の内容が端末の外に出ることもありません。

SwiftUI 製で、外部ライブラリは使っていません。

## 必要なもの

- iOS 26 以上で、Apple Intelligence に対応した端末（iPhone 15 Pro 以降など）。設定で Apple Intelligence をオンにしておきます。
- ビルドには Xcode 26 以上と [XcodeGen](https://github.com/yonaskolb/XcodeGen)。
- 端末が非対応・オフ・モデル準備中のときは、アプリが理由と対処を画面に出します。

## 使い方

1. YouTube の URL を入れます（貼り付けボタンが使えます）。
2. 「取り出したいこと」のひな形を選ぶか、指示を書き換えます。
3. 「ぬき出す」を押すと、結果が流れるように表示されます。コピー・共有もできます。

字幕がない動画や、取得に失敗した動画は、「字幕のテキストを自分で貼り付ける」に字幕を入れて使います。貼り付けた字幕は、URL より優先されます。

## 動かし方

```bash
brew install xcodegen
xcodegen generate
open MovieLLM.xcodeproj
```

`.xcodeproj` は `project.yml` から生成するので、リポジトリには含めていません。実機で動かすときは、`project.yml` の `DEVELOPMENT_TEAM` に自分のチーム ID を入れ、必要なら `PRODUCT_BUNDLE_IDENTIFIER` も変えてください。

テストは次のコマンドで動きます。iOS 26 以上のシミュレーターを指定してください。

```bash
xcodebuild test \
  -project MovieLLM.xcodeproj -scheme MovieLLM \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

テストでは AI と通信を偽の実装に差し替えているので、Apple Intelligence もネットワークも要りません。

## 仕組み

```
URL ─→ 字幕の取得 ─→ 区間に分ける ─→ 区間ごとにメモ ─→ メモをまとめる ─→ 結果
        YouTube      TranscriptChunker   map              reduce（ストリーミング）
```

- **字幕の取得**（`YouTubeTranscriptService`）: YouTube の内部 API（InnerTube）に動画 ID を送り、字幕の XML を取って読み取ります。日本語など端末の言語を優先し、手動の字幕を自動生成より先に選びます。公式 API ではないので、YouTube 側の変更で動かなくなることがあります。そのときのために、貼り付けの入口を残しています。
- **分割と抽出**（`Extractor`）: 端末内モデルは文脈が短いので、長い字幕は約1,100文字ごとに分け、区間ごとに「指示に関係する情報のメモ」にします。関係がない区間は「なし」として捨てます。メモが長ければまとめ直し、最後に指示どおりの形に整えます。短い字幕は1回で済ませます。区間が文脈をあふれたときは、半分に割ってやり直します。
- **ノイズの除去**: プロンプト（`Prompts.system`）で、雑談・あいさつ・感想・家族や出演者の反応・宣伝を捨て、字幕にないことを足さないよう指示しています。音声認識の誤変換は、文脈から直すよう頼んでいます。字幕側でも、「[音楽]」「♪〜♪」のような効果音の表記は先に捨てます。
- **AI の呼び出し**は `LocalLLM` プロトコルに集約しています。ビューモデルとテストはこれだけに依存し、実装は `AppleIntelligenceLLM` です。

```
MovieLLM/
├─ Models/        字幕の型、YouTube の URL 解析
├─ Services/      LocalLLM と Apple 実装、字幕の取得・解析・分割、抽出、プロンプト
├─ ViewModels/    抽出の状態（取得中・読み込み中・まとめ中・完了・失敗）
└─ Views/         SwiftUI の画面
```

## 端末内モデルの癖

- 小さなモデルなので、分量を取り違えたり、字幕にない内容を足したりすることがあります。大事な情報は元の動画でも確かめてください。
- 安全フィルタが反応して、答えが止まることがあります。その場合は画面に理由を出します。
- 結果が空になる指示（動画に該当する内容がない場合）は、「見つかりませんでした」と出します。

## これからの課題

- YouTube アプリの共有メニューから直接 URL を受け取る（Share Extension）
- 字幕がない動画の音声認識
- 結果の保存と履歴
