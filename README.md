# 動画ぬき出し (MovieLLM)

動画の字幕や Web ページ、音声ファイルから必要な情報だけを抽出する iOS アプリです。

レシピ動画から雑談や宣伝を省いて材料と手順だけを抜き出したり、長尺動画の要点や数値・固有名詞を整理したりできます。言語処理には iOS 26 の Foundation Models（端末内の Apple Intelligence）を使用しており、外部 API キーは不要です。

## 動作環境

- iOS 26 以降（Apple Intelligence 対応端末）
- Xcode 26 以降
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## 機能

- **入力元**
  - **YouTube URL**: 字幕トラックを取得して抽出します。
  - **Web ページ URL**: HTML からナビゲーション等を除いた本文（最大約3万文字）を取得します。Shift_JIS / EUC-JP にも対応しています。
  - **動画・音声ファイル**: 写真ライブラリやファイルから読み込み、`SpeechAnalyzer` で端末内文字起こし（日本語）を行います。
  - **テキスト直接入力**: 字幕や本文をそのまま貼り付けて処理できます。取得失敗時は自動でこの入力欄に切り替わります。
- **抽出・追加質問・セッション履歴**
  - プリセット（レシピ・要点・手順・数字と固有名詞）または自由記述で抽出内容を指定できます。
  - 長文は約 1,100 文字単位で分割して要点メモを作成し、統合してから最終結果をストリーミング表示します。
  - 抽出完了後は同じ画面で元の文章に対する追加質問が可能です。
  - 完了したセッションは元の文章ごと端末内に自動保存され、履歴一覧からいつでも再開・追加質問・削除できます。
  - 初回起動時にはスポットライト形式の操作ガイドが表示され、設定画面からいつでも再表示できます。

## セットアップ

`.xcodeproj` は `project.yml` から生成します。

```bash
brew install xcodegen
xcodegen generate
open MovieLLM.xcodeproj
```

実機ビルド時は `Config/Local.xcconfig.example` を `Config/Local.xcconfig` にコピーし、`DEVELOPMENT_TEAM` を設定してください。

## テスト

```bash
xcodebuild test \
  -project MovieLLM.xcodeproj \
  -scheme MovieLLM \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

## 制限事項

- YouTube の字幕取得は非公式エンドポイント（InnerTube）を利用しているため、仕様変更により取得できなくなる場合があります。
- ログインが必要な Web ページや、クライアント側 JavaScript で本文を描画するページは読み取れません。
- 端末内モデルの特性上、数値の取り違えや安全フィルタによる中断が起きることがあります。

## Privacy Policy

【利用者情報の第三者提供】  
本アプリでは、利用者の個人情報を第三者へ提供することはありません。<br><br>

お問い合わせ先  
ご不明な点がありましたら、vivithotta@icloud.comまでお問合せください。<br><br>
