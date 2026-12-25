import Foundation

/// The three equal ways to a transcript: WhisperKit, an imported file, or pasted text.
enum TranscriptEngine {
    /// File whose sound is transcribed, and the shift back to camera time.
    static func audioSource(of item: MediaItem) -> (url: URL, offset: Double) {
        if let link = item.externalAudio { return (AppFolders.media.appendingPathComponent(link.fileName), link.offset) }
        return (AppFolders.media.appendingPathComponent(item.fileName), 0)
    }

    static func transcribe(_ item: MediaItem, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        let words = place(try await listen(to: audioSource(of: item).url, model: model, onText: onText), in: item)
        guard !words.isEmpty else { throw KadrError.noSpeech }
        return words
    }

    /// Words in the time of the sound file.
    static func listen(to url: URL, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        let words = try await WhisperKitService.shared.transcribe(url, model: model, onText: onText)
        return (try? await AudioAnalyzer.shared.envelope(of: url)).map { WordEdges.refined(words, envelope: $0) } ?? words
    }

    /// Words of a sound file on the clock of the camera, with identifiers of their own.
    static func place(_ words: [TranscriptWord], in item: MediaItem) -> [TranscriptWord] {
        words.compactMap { word in
            let span = item.cameraSpan(of: TimeSpan(start: word.start, end: word.end))
            guard min(span.end, item.duration) - max(span.start, 0) > 0.02 else { return nil }
            var word = word
            (word.id, word.start, word.end) = (UUID(), max(0, span.start), min(span.end, item.duration))
            return word
        }
    }

    static func importFile(_ url: URL, limit: Double) throws -> [TranscriptWord] {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        return clamped(try SubtitleParser.parse(Data(contentsOf: url), fileExtension: url.pathExtension), limit: limit)
    }

    /// Spreads pasted text over the detected speech.
    static func align(_ text: String, to item: MediaItem) async throws -> [TranscriptWord] {
        let source = audioSource(of: item)
        let speech = try await AudioAnalyzer.shared.speech(in: source.url)
        let words = TranscriptAligner.align(text: text, speech: speech)
        guard !words.isEmpty else { throw KadrError.noSpeech }
        return place(words, in: item)
    }

    /// "Doprecyzuj dopasowanie": the text of the user on the clock of Whisper.
    static func refine(_ text: String, item: MediaItem, model: WhisperModel, onText: @escaping @Sendable (String) -> Void) async throws -> [TranscriptWord] {
        let anchors = try await transcribe(item, model: model, onText: onText)
        return TranscriptAligner.refine(text: text, anchors: anchors)
    }

    private static func clamped(_ words: [TranscriptWord], limit: Double) -> [TranscriptWord] {
        words.compactMap { word in
            var word = word
            word.start = max(0, word.start)
            word.end = min(limit, word.end)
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
