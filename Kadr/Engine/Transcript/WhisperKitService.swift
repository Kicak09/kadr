import AVFoundation
import Foundation
@preconcurrency import WhisperKit

enum WhisperModel: String, CaseIterable, Sendable, Identifiable {
    /// Highest accuracy for Polish
    case accurate = "large-v3-v20240930_626MB"
    case turbo = "large-v3-v20240930_turbo"
    /// Small download, good for a quick first text
    case quick = "small_216MB"
    var id: String { rawValue }
    /// Size of the download, rounded
    var megabytes: Int { switch self { case .accurate: 626; case .turbo: 1600; case .quick: 216 } }
}

/// On-device transcription. The network is used once, to download the model files.
actor WhisperKitService {
    static let shared = WhisperKitService()

    private final class Engine: @unchecked Sendable {
        let kit: WhisperKit
        init(_ kit: WhisperKit) { self.kit = kit }

        // Runs outside of the actor; calls never overlap, because the actor awaits each one.
        nonisolated func transcribe(path: String, options: DecodingOptions, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptionResult] {
            try await kit.transcribe(audioPath: path, audioInputOptions: AudioInputOptions(audioLoadingMode: .incremental(chunkDurationSeconds: 60, maxBufferedChunks: 1)),
                                     decodeOptions: options) { progress in
                onText(progress.text)
                return Task.isCancelled ? false : nil
            }
        }

        nonisolated func unload() async { await kit.unloadModels() }
    }

    private var engine: (model: WhisperModel, value: Engine)?

    private nonisolated static func marker(_ model: WhisperModel) -> URL {
        AppFolders.models.appendingPathComponent(model.rawValue + ".ready")
    }

    /// Folder of a completely downloaded model. The marker is written last, so an interrupted download does not count.
    nonisolated static func downloadedFolder(_ model: WhisperModel) -> URL? {
        guard let relative = try? String(contentsOf: marker(model), encoding: .utf8) else { return nil }
        let folder = AppFolders.models.appendingPathComponent(relative)
        return FileManager.default.fileExists(atPath: folder.path) ? folder : nil
    }

    func download(_ model: WhisperModel, progress: @escaping @Sendable (Double) -> Void) async throws {
        let folder: URL
        do {
            folder = try await WhisperKit.download(variant: model.rawValue, downloadBase: AppFolders.models) { progress(min($0.fractionCompleted, 0.99)) }
        } catch {
            try Task.checkCancellation()
            DiagnosticLog.shared.add("ERROR", "speech model download: \(error)")
            throw KadrError.modelDownload
        }
        try Task.checkCancellation()
        DiagnosticLog.shared.add("SPEECH", "model files downloaded: \(model.rawValue)")
        progress(1)
        // The first load also fetches the tokenizer and lets Core ML specialise the model for this chip.
        engine = nil
        do {
            engine = (model, Engine(try await WhisperKit(Self.configuration(folder: folder, allowsDownload: true))))
        } catch {
            try Task.checkCancellation()
            DiagnosticLog.shared.add("ERROR", "speech model preparation: \(error)")
            throw KadrError.modelDownload
        }
        let base = AppFolders.models.standardizedFileURL.path
        let relative = folder.standardizedFileURL.path.replacingOccurrences(of: base, with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        try relative.write(to: Self.marker(model), atomically: true, encoding: .utf8)
    }

    private static func configuration(folder: URL, allowsDownload: Bool) -> WhisperKitConfig {
        WhisperKitConfig(downloadBase: AppFolders.models, modelFolder: folder.path, tokenizerFolder: AppFolders.models,
                         verbose: false, prewarm: true, load: true, download: allowsDownload)
    }

    func transcribe(_ url: URL, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        guard let folder = Self.downloadedFolder(model) else { throw KadrError.modelMissing }
        if engine?.model != model {
            await engine?.value.unload()
            engine = nil
            engine = (model, Engine(try await WhisperKit(Self.configuration(folder: folder, allowsDownload: false))))
        }
        guard let engine else { throw KadrError.modelMissing }

        // One worker and voice activity chunks keep an hour of video inside the 8 GB budget.
        let options = DecodingOptions(task: .transcribe, language: "pl", usePrefillPrompt: true, detectLanguage: false,
                                      skipSpecialTokens: true, wordTimestamps: true, concurrentWorkerCount: 1, chunkingStrategy: .vad)
        // Films from the camera are not readable as audio files everywhere, and some carry several sound tracks. A plain wave file always works.
        let sound = FileManager.default.temporaryDirectory.appendingPathComponent("speech-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: sound) }
        try await SpeechFile.write(url, to: sound)
        let results = try await engine.value.transcribe(path: sound.path, options: options, onText: onText)
        try Task.checkCancellation()
        let words = results.flatMap(\.segments).flatMap { segment -> [TranscriptWord] in
            let timed = (segment.words ?? []).compactMap { word -> TranscriptWord? in
                let text = word.word.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : TranscriptWord(text: text, start: Double(word.start), end: Double(word.end), confidence: (Double(word.probability) * 100).rounded() / 100)
            }
            return timed.isEmpty ? TranscriptAligner.spread(segment.text, over: TimeSpan(start: Double(segment.start), end: Double(segment.end))) : timed
        }
        guard !words.isEmpty else { throw KadrError.noSpeech }
        return SubtitleParser.normalized(words)
    }

    func unload() async {
        await engine?.value.unload()
        engine = nil
    }

    nonisolated static func delete(_ model: WhisperModel) {
        if let folder = downloadedFolder(model) { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.removeItem(at: marker(model))
    }
}

/// 16 kHz mono, the format Whisper listens to.
enum SpeechFile {
    static func write(_ source: URL, to target: URL) async throws {
        let rate = 16_000.0
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false) else { throw KadrError.noAudioTrack }
        let file = try AVAudioFile(forWriting: target, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
                                                                 AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false],
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        try await AudioFileReader.read(source, sampleRate: rate, channels: 1) { samples in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let channel = buffer.floatChannelData?[0] else { throw KadrError.noAudioTrack }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            for (index, sample) in samples.enumerated() { channel[index] = sample }
            try file.write(from: buffer)
        }
    }
}
