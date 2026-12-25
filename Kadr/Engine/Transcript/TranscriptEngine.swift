import Foundation

/// The three equal ways to a transcript: WhisperKit, an imported file, or pasted text.
enum TranscriptEngine {
    /// File whose sound is transcribed, and the shift back to camera time.
    static func audioSource(of item: MediaItem) -> (url: URL, offset: Double) {
        if let link = item.externalAudio { return (AppFolders.media.appendingPathComponent(link.fileName), link.offset) }
        return (AppFolders.media.appendingPathComponent(item.fileName), 0)
    }

    static func transcribe(_ item: MediaItem, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        let source = audioSource(of: item)
        let words = try await WhisperKitService.shared.transcribe(source.url, model: model, onText: onText)
        let refined = (try? await AudioAnalyzer.shared.envelope(of: source.url)).map { WordEdges.refined(words, envelope: $0) } ?? words
        return shifted(refined, by: -source.offset, limit: item.duration)
    }

    static func importFile(_ url: URL, limit: Double) throws -> [TranscriptWord] {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        return shifted(try SubtitleParser.parse(Data(contentsOf: url), fileExtension: url.pathExtension), by: 0, limit: limit)
    }

    /// Spreads pasted text over the detected speech.
    static func align(_ text: String, to item: MediaItem) async throws -> [TranscriptWord] {
        let source = audioSource(of: item)
        let speech = try await AudioAnalyzer.shared.speech(in: source.url)
        let words = TranscriptAligner.align(text: text, speech: speech)
        guard !words.isEmpty else { throw KadrError.noSpeech }
        return shifted(words, by: -source.offset, limit: item.duration)
    }

    /// "Doprecyzuj dopasowanie": the text of the user on the clock of Whisper.
    static func refine(_ text: String, item: MediaItem, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        let anchors = try await transcribe(item, model: model, onText: onText)
        return TranscriptAligner.refine(text: text, anchors: anchors)
    }

    private static func shifted(_ words: [TranscriptWord], by offset: Double, limit: Double) -> [TranscriptWord] {
        words.compactMap { word in
            var word = word
            word.start = max(0, word.start + offset)
            word.end = min(limit, word.end + offset)
            return word.end > word.start ? word : nil
        }
    }

    /// Marks one meaningful word in most sentences, so highlight styles have something to work with.
    static func markKeywords(_ words: [TranscriptWord]) -> [TranscriptWord] {
        var result = words
        var sentence: [Int] = []
        func flush() {
            if let best = sentence.max(by: { words[$0].text.count < words[$1].text.count }), FillerDetector.normalize(words[best].text).count >= 6 {
                result[best].isEmphasized = true
            }
            sentence = []
        }
        for index in words.indices {
            result[index].isEmphasized = false
            sentence.append(index)
            let endsSentence = words[index].text.last.map { ".?!…".contains($0) } ?? false
            if endsSentence || sentence.count >= 14 { flush() }
        }
        flush()
        return result
    }
}
