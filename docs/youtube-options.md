# YouTube を使い続けるための選択肢（2026-12-10 調査）

**決定（2026-12-10）:** C の方式を採用。アプリは YouTube の文字起こしの開き方を案内し、利用者が貼り付けた文章だけを扱う。下の「結論」は決定前の提案。

**決定の変更（2027-01-02）:** C を標準のまま残し、B を任意の機能として追加。利用者が自分の Gemini API キーを保存したときだけ、動画の URL を Gemini API に送る。自前サーバーと Firebase は使わない。B の年齢条件（18 歳未満が使いそうなアプリは不可）の解釈は未解決のまま。

## 結論

- おすすめは **公式の YouTube Data API で概要欄を読む方式**。端末内 AI のままで、条件が軽い。ただし動画で話している内容は取れない。
- 話している内容まで必要なら **Gemini API に YouTube の URL を渡す方式**。ただし 18 歳未満が使いそうなアプリでは使えない。
- 今の方式（非公開の接続先）は、YouTube の開発者ポリシーが禁じる使い方にあたる。

## 似たアプリの状況

App Store の説明とプライバシーポリシーに書かれている内容だけを記載する。

| アプリ | 説明されている処理 | 開示している外部サービス |
|---|---|---|
| [Plum](https://apps.apple.com/app/id6756504374) | AI が動画を「見る」 | OpenAI（文章の解析） |
| [Pare](https://apps.apple.com/app/id6761906102) | AI が動画を「見る」。字幕にも言及 | 自社サーバー経由で OpenRouter / Google Gemini（ポリシーはページ本文のみ言及） |
| [ReciReel](https://apps.apple.com/app/id6763971435) | 動画そのものを解析 | Google Gemini（動画ファイルを送信）、Cohere。年齢 16+ |
| [Easy Recipe](https://apps.apple.com/ph/app/id6765460599) | 音声と文字起こしを端末内で処理 | Apple Intelligence、Private Cloud Compute |
| [Foryoueats](https://apps.apple.com/app/id6744945610) | 文字起こしを読む | 取得方法の記載なし |
| [Esse](https://apps.apple.com/app/id6751778111) | 文字起こしを読む | 不明（ポリシーが開けない） |
| [Video Summarize for Youtube](https://apps.apple.com/app/id6738119841) | 文字起こしを読む | 不明（ポリシーが読めない） |

- 読めたポリシーの中に、YouTube の許可や公式 YouTube API の利用を書いたものはなかった。
- 似たアプリが公開されていることは、許可されている根拠にはならない。
- YouTube 要約アプリが 5.2.3 で却下され、どう直して通ったかという事例は見つからなかった。

## 選択肢

### A. 公式 YouTube Data API で概要欄を読む（おすすめ）

- 公開動画のタイトルと概要欄は、API キーで取得できる（[videos.list](https://developers.google.com/youtube/v3/docs/videos/list)）。
- 他人の動画の字幕は取得できない。ダウンロードには字幕の編集権限が必要（[captions.download](https://developers.google.com/youtube/v3/docs/captions/download)）。
- 条件（[開発者ポリシー](https://developers.google.com/youtube/terms/developer-policies)）:
  - YouTube が出典であることを表示する。
  - YouTube の利用規約へのリンクを置く。
  - プライバシーポリシーに、YouTube API の利用と Google のプライバシーポリシーを書く。
  - 取得したデータの保存は 30 日まで。履歴の保存方法を変える必要がある。
- 不確かな点: 「API データから派生データを作らない」という条項がある。AI での抜き出しが該当するかは明記されていない。ページの後半は要約でしか確認できていない。
- 必要な作業: Google Cloud で API キーを作る（ご自身で行う）。

### B. Gemini API に YouTube の URL を渡す

- 公開動画の URL を渡して内容を解析できる（[Video understanding](https://ai.google.dev/gemini-api/docs/video-understanding)）。
- プレビュー扱いで現在は無料。料金と上限は変わる予定。無料枠は 1 日 8 時間分まで（アプリ全体で共有されるとみられる）。
- 条件（[Gemini API 追加規約](https://ai.google.dev/gemini-api/terms)）:
  - 18 歳未満が対象、または使いそうなアプリでは使えない。
  - EEA・英国・スイスで提供する場合は有料プランが必要。
  - 無料枠の入出力は Google の製品改善に使われ、人が読むことがある。
  - 「業務目的の開発者向けで、消費者向けではない」という一文があり、解釈の確認が必要。
- Firebase AI Logic 経由なら自前サーバーは不要。同様の年齢制限がある（[Google Cloud の規約](https://cloud.google.com/terms/service-terms)、要約でのみ確認）。
- アプリへの影響: 端末内で完結しなくなる。第三者の AI に送ることの説明と同意画面が必要になる可能性がある。
- 審査への説明: Google が公式に提供する機能という根拠は示せる。承認が保証されるわけではない。

### C. 利用者が文字起こしを貼り付ける

- 今の「文章」タブでそのまま使える。アプリは YouTube に接続しない。
- iPhone の YouTube アプリは文字起こしを表示できるがコピーできない、という解説が複数ある（非公式情報、未確認）。

### D. 今の方式のまま返信する

- 返信文は事実どおりなので、そのまま送って Apple の判断を見ることはできる。
- 通った場合も、YouTube の許可がない状態は変わらない。接続先の仕様変更で突然使えなくなる可能性もある。
