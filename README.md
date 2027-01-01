# 動画ぬき出し (MovieLLM)

動画の字幕や Web ページ、音声ファイルから必要な情報だけを抽出する iOS アプリです。

レシピ動画から雑談や宣伝を省いて材料と手順だけを抜き出したり、長尺動画の要点や数値・固有名詞を整理したりできます。言語処理の標準は iOS 26 の Foundation Models（端末内の Apple Intelligence）で、API キーは不要です。自分の Claude API キーを登録すると、Claude に切り替えられます。自分の Gemini API キーを登録すると、文字起こしがない YouTube 動画も Gemini に読み取らせて使えます。

## 動作環境

- iOS 26 以降（Apple Intelligence 対応端末。Claude を使う場合は非対応端末でも可）
- Xcode 26 以降
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## 機能

- **入力元**
  - **YouTube（標準）**: アプリは YouTube からデータを取得しません。YouTube の URL を入力すると、YouTube で文字起こしを開いて貼り付ける手順を案内します。貼り付けた文字起こしの時刻表示は取り除きます。
  - **YouTube（Gemini、任意）**: 設定で自分の Gemini API キーを保存すると、動画 1 本の URL を Google の Gemini API（Interactions API、`store: false`）に送り、Gemini が読み取った内容を文章として受け取ります。文字起こしがない動画も使えます。アプリ自身は YouTube に接続しません。取り出しと追加質問は、「使う AI」で選んだ AI が行います。モデルは `gemini-helium`（標準）と `gemini-3.8-flash` から選べます。キーの保存時に、18 歳以上であることと送信内容への同意を求めます。
  - **Web ページ URL**: HTML からナビゲーション等を除いた本文（最大約3万文字）を取得します。Shift_JIS / EUC-JP にも対応しています。
  - **動画・音声ファイル**: 写真ライブラリやファイルから読み込み、`SpeechAnalyzer` で端末内文字起こし（日本語）を行います。
  - **テキスト直接入力**: 文字起こしや本文をそのまま貼り付けて処理できます。取得失敗時は自動でこの入力欄に切り替わります。
- **音声入力**: 「取り出したいこと」「追加で質問」「文章」の各欄で、マイクボタンを押して話すと文字になります（日本語、端末内で認識）。ひな形のままの指示は置き換え、自分で書いた文には続けて入力します。
- **AI の切り替え**（設定 →「使う AI」）
  - **端末内（標準）**: Apple Intelligence。文章を外部に送信しません。
  - **Claude**: 自分の API キーを使います。Claude Pro / Max の契約ではなく、従量課金の API キーが必要です。標準は `claude-opus-5-5` で、`claude-sonnet-5-5` と `claude-haiku-5-5` も選べます。長文も約20万文字までは分割せずに処理します。
  - 切り替え時に送信内容への同意を求めます。キーは端末のキーチェーンに保存します。
  - Opus と Sonnet では、安全分類器で止まったときに API 側で別モデルへ再実行する機能（`fallbacks`、ベータ）を有効にしています。
- **抽出・追加質問・セッション履歴**
  - プリセット（レシピ・要点・手順・数字と固有名詞）または自由記述で抽出内容を指定できます。
  - 端末内の AI では、長文を約 1,100 文字単位で分割して要点メモを作成し、統合してから最終結果をストリーミング表示します。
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

- Gemini の API キーがない場合、YouTube の動画は、利用者が文字起こしをコピーして貼り付ける必要があります。文字起こしがない動画は使えません。
- Gemini で読めるのは公開されている動画だけです。限定公開・非公開の動画、チャンネルや再生リストの URL は読めません。無料枠で読めるのは 1 日あたり動画 8 時間分までです。
- Gemini API の YouTube URL 対応はプレビュー扱いで、料金と上限は変わる可能性があります。Gemini API の規約上、18 歳未満の方は使えません。
- ログインが必要な Web ページや、クライアント側 JavaScript で本文を描画するページは読み取れません。
- 端末内モデルの特性上、数値の取り違えや安全フィルタによる中断が起きることがあります。

## Privacy Policy

【利用者情報の第三者提供】  
標準の設定では、入力した文章は端末内だけで処理し、第三者へ提供しません。<br>
利用者が設定で Claude を選び、送信に同意した場合に限り、元の文章、指示、質問、直前の回答の一部を、利用者自身の API キーを使って Anthropic, PBC に送信します。送信後の取り扱いは [Anthropic のプライバシーポリシー](https://www.anthropic.com/legal/privacy) に従います。設定を「端末内」に戻すと送信は止まります。<br>
利用者が設定で Gemini の API キーを保存し、送信に同意した場合に限り、YouTube の URL で「ぬき出す」を押すたびに、その動画の URL と読み取りの指示文を、利用者自身の API キーを使って Google LLC に送信します。送信後の取り扱いは [Google のプライバシーポリシー](https://policies.google.com/privacy) と [Gemini API の利用規約](https://ai.google.dev/gemini-api/terms) に従います。キーを削除すると送信は止まります。Gemini を使う機能は 18 歳以上の方だけが利用できます。<br>
API キーは端末のキーチェーンに保存し、開発者には送信しません。<br><br>

【マイクの利用】  
音声入力のボタンで開始してから終了するまでの間だけマイクを使い、音声は端末内で文字に変換します。音声は保存も送信もしません。<br><br>

お問い合わせ先  
ご不明な点がありましたら、vivithotta@icloud.comまでお問合せください。<br><br>
