import SwiftUI

/// Shown when the entered address points at YouTube.
/// With a saved Gemini key a single video can be read by Gemini.
/// Otherwise the user opens the transcript in YouTube and brings the text back.
struct YouTubeGuideView: View {
    /// What Gemini can do with the entered address.
    enum VideoReading {
        case ready, needsKey, notOneVideo
    }

    let page: URL
    let reading: VideoReading
    let onPasteText: () -> Void

    private static let steps = [
        "YouTube を開き、動画の概要欄で「文字起こしを表示」を選びます。",
        "文字起こしをコピーします。コピーできないときは、スクリーンショットを撮り、「写真」アプリで文字を長押ししてコピーします。",
        "このアプリに戻り、「文章」に貼り付けます。",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if reading == .ready {
                Label("Gemini がこの動画を読み取ります", systemImage: "play.rectangle")
                    .font(.subheadline.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("「ぬき出す」を押すと、動画の URL を Google に送信します。文字起こしがない動画も使えます。限定公開や非公開の動画は読めません。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Divider()
            }

            Text(reading == .ready ? "送信せずに、文字起こしを貼り付けて使うこともできます" : "YouTube は文字起こしを貼り付けて使います")
                .font(.subheadline.bold())
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1).")
                        .monospacedDigit()
                    Text(step)
                }
                .font(.footnote)
                .accessibilityElement(children: .combine)
            }

            Link(destination: page) {
                Label("YouTube を開く", systemImage: "arrow.up.right.square")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button(action: onPasteText) {
                Label("文章の入力欄へ", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if reading == .needsKey {
                Text("文字起こしがない動画は、「設定」で Gemini の API キーを保存すると読み取れます。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if reading == .notOneVideo {
                Text("文字起こしがない動画もあります。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .controlSize(.large)
    }
}
