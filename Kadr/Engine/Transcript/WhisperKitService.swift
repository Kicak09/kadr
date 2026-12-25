import Foundation
@preconcurrency import WhisperKit

enum WhisperModel: String, CaseIterable, Sendable, Identifiable {
    /// Highest accuracy for Polish
    case accurate = "large-v3-v20240930_626MB"
    case turbo = "large-v3-v20240930_turbo"
    var id: String { rawValue }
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

    nonisolated static var isSupported: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }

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
        guard Self.isSupported else { throw KadrError.simulatorUnsupported }
        let folder = try await WhisperKit.download(variant: model.rawValue, downloadBase: AppFolders.models) { progress($0.fractionCompleted * 0.95) }
        // The first load also fetches the tokenizer and lets Core ML specialise the model for this chip.
        engine = nil
        engine = (model, Engine(try await WhisperKit(Self.configuration(folder: folder, allowsDownload: true))))
        let base = AppFolders.models.standardizedFileURL.path
        let relative = folder.standardizedFileURL.path.replacingOccurrences(of: base, with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        try relative.write(to: Self.marker(model), atomically: true, encoding: .utf8)
        progress(1)
    }

    private static func configuration(folder: URL, allowsDownload: Bool) -> WhisperKitConfig {
        WhisperKitConfig(downloadBase: AppFolders.models, modelFolder: folder.path, tokenizerFolder: AppFolders.models,
                         verbose: false, prewarm: true, load: true, download: allowsDownload)
    }

    func transcribe(_ url: URL, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        guard Self.isSupported else { throw KadrError.simulatorUnsupported }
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
        let results = try await engine.value.transcribe(path: url.path, options: options, onText: onText)
        try Task.checkCancellation()
        let words = results.flatMap(\.segments).flatMap { segment -> [TranscriptWord] in
            let timed = (segment.words ?? []).compactMap { word -> TranscriptWord? in
                let text = word.word.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : TranscriptWord(text: text, start: Double(word.start), end: Double(word.end))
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
