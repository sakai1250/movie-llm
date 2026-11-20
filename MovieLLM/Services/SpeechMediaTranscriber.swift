import AVFoundation
import Foundation
import Speech

protocol MediaTranscribing {
    /// 動画または音声のファイルを、端末の中で文字に起こす。
    func transcribe(fileURL: URL) async throws -> Transcript
}

/// iOS 26 の SpeechAnalyzer（端末内の音声認識）で、ファイルの音声を文字に起こす。通信はしない。
/// 初回は、言語ごとの音声認識モデルのダウンロードが入ることがある。
struct SpeechMediaTranscriber: MediaTranscribing {
    var locale = Locale(identifier: "ja-JP")

    func transcribe(fileURL: URL) async throws -> Transcript {
        guard SpeechTranscriber.isAvailable else { throw SourceError.speechUnavailable }
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw SourceError.speechLanguageUnsupported
        }
        let transcriber = SpeechTranscriber(locale: supported, preset: .transcription)

        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
            let audioURL = try await MediaAudio.extractAudio(from: fileURL)
            defer { try? FileManager.default.removeItem(at: audioURL) }
            let lines = try await recognize(audioURL, with: transcriber)
            guard !lines.isEmpty else { throw SourceError.noSpeech }
            return Transcript(title: nil, languageCode: supported.identifier, segments: lines)
        } catch let error as SourceError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SourceError.speechFailed(error.localizedDescription)
        }
    }

    private func recognize(_ audioURL: URL, with transcriber: SpeechTranscriber) async throws -> [String] {
        let file = try AVAudioFile(forReading: audioURL)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        // 結果は、解析と並行して流れてくる。先に受け取る側を動かしておく。
        let collector = Task { () -> [String] in
            var lines: [String] = []
            for try await result in transcriber.results {
                let text = String(result.text.characters).trimmed
                if !text.isEmpty { lines.append(text) }
            }
            return lines
        }
        do {
            if let last = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            return try await collector.value
        } catch {
            collector.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }
}

/// 動画から音声だけを取り出す（音声ファイルも、形式をそろえるため同じ処理を通す）。
enum MediaAudio {
    static func extractAudio(from url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let tracks: [AVAssetTrack]
        do {
            tracks = try await asset.loadTracks(withMediaType: .audio)
        } catch {
            throw SourceError.unsupportedFile
        }
        guard !tracks.isEmpty else { throw SourceError.noAudio }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw SourceError.unsupportedFile
        }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        try await session.export(to: output, as: .m4a)
        return output
    }
}
