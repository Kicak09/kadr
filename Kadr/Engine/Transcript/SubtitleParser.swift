import Foundation

enum SubtitleError: LocalizedError, Equatable {
    case unsupportedFormat
    case noCues

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: L.Errors.subtitleFormat
        case .noCues: L.Errors.subtitleEmpty
        }
    }
}

/// Reads .srt, .vtt and Whisper .json (OpenAI Whisper and whisper.cpp) into timed words.
enum SubtitleParser {
    static func parse(_ data: Data, fileExtension: String) throws -> [TranscriptWord] {
        let words: [TranscriptWord]
        switch fileExtension.lowercased() {
        case "json": words = try parseJSON(data)
        case "srt", "vtt": words = parseCues(decodeText(data))
        default: throw SubtitleError.unsupportedFormat
        }
        guard !words.isEmpty else { throw SubtitleError.noCues }
        return normalized(words)
    }

    /// UTF-8 first, then the encodings Polish subtitle files still come in.
    static func decodeText(_ data: Data) -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) { return text }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1250)
            ?? String(decoding: data, as: UTF8.self)
        return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    // MARK: SRT / VTT

    static func parseCues(_ text: String) -> [TranscriptWord] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var words: [TranscriptWord] = []
        var index = 0
        while index < lines.count {
            guard let span = parseTimingLine(lines[index]) else { index += 1; continue }
            index += 1
            var body: [String] = []
            while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).isEmpty,
                  parseTimingLine(lines[index]) == nil {
                body.append(lines[index])
                index += 1
            }
            words += cueWords(body.joined(separator: " "), span: span)
        }
        return words
    }

    private static func parseTimingLine(_ line: String) -> TimeSpan? {
        guard let arrow = line.range(of: "-->") else { return nil }
        let left = line[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
        let right = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
        guard let end = right.split(separator: " ").first,
              let a = parseTimestamp(left), let b = parseTimestamp(String(end)), b > a else { return nil }
        return TimeSpan(start: a, end: b)
    }

    /// "01:02:03,456", "02:03.456"
    static func parseTimestamp(_ text: String) -> Double? {
        let parts = text.replacingOccurrences(of: ",", with: ".").split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var seconds = 0.0
        for part in parts {
            guard let value = Double(part), value >= 0 else { return nil }
            seconds = seconds * 60 + value
        }
        return seconds
    }

    /// Honours WebVTT word timestamps (`<00:00:01.200>word`), else spreads words by length.
    private static func cueWords(_ body: String, span: TimeSpan) -> [TranscriptWord] {
        var chunks: [(start: Double?, text: String)] = [(nil, "")]
        var remaining = Substring(body)
        while let open = remaining.firstIndex(of: "<") {
            chunks[chunks.count - 1].text += remaining[..<open]
            guard let close = remaining[open...].firstIndex(of: ">") else {
                chunks[chunks.count - 1].text += remaining[open...]
                remaining = ""
                break
            }
            if let time = parseTimestamp(String(remaining[remaining.index(after: open)..<close])) {
                chunks.append((time, ""))
            }
            remaining = remaining[remaining.index(after: close)...]
        }
        chunks[chunks.count - 1].text += remaining

        var words: [TranscriptWord] = []
        for (index, chunk) in chunks.enumerated() {
            let start = min(max(chunk.start ?? span.start, span.start), span.end)
            let nextStart = index + 1 < chunks.count ? (chunks[index + 1].start ?? span.end) : span.end
            words += TranscriptAligner.spread(unescape(chunk.text), over: TimeSpan(start: start, end: max(start, min(nextStart, span.end))))
        }
        return words
    }

    private static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: #"\{\\[^}]*\}"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
    }

    // MARK: JSON

    private struct WhisperFile: Decodable {
        struct Word: Decodable {
            var word: String?
            var text: String?
            var start: Double?
            var end: Double?
            var probability: Double?
        }
        struct Segment: Decodable {
            var start: Double
            var end: Double
            var text: String
            var words: [Word]?
        }
        struct Offsets: Decodable { var from: Double; var to: Double }
        struct Token: Decodable { var text: String; var offsets: Offsets? }
        struct CppSegment: Decodable { var offsets: Offsets; var text: String; var tokens: [Token]? }

        var segments: [Segment]?
        var words: [Word]?
        var transcription: [CppSegment]?
    }

    static func parseJSON(_ data: Data) throws -> [TranscriptWord] {
        let decoder = JSONDecoder()
        let file: WhisperFile
        do {
            // Some apps export a bare list of segments.
            if let list = try? decoder.decode([WhisperFile.Segment].self, from: data) {
                file = WhisperFile(segments: list)
            } else {
                file = try decoder.decode(WhisperFile.self, from: data)
            }
        } catch {
            throw SubtitleError.unsupportedFormat
        }
        if let segments = file.segments, segments.contains(where: { !($0.words ?? []).isEmpty }) || file.words == nil {
            return segments.flatMap { segment -> [TranscriptWord] in
                let timed = timedWords(segment.words ?? [])
                return timed.isEmpty
                    ? TranscriptAligner.spread(segment.text, over: TimeSpan(start: segment.start, end: segment.end)) : timed
            }
        }
        if let words = file.words { return timedWords(words) }
        if let segments = file.transcription { return segments.flatMap(cppWords) }
        throw SubtitleError.unsupportedFormat
    }

    private static func timedWords(_ words: [WhisperFile.Word]) -> [TranscriptWord] {
        words.compactMap { word in
            guard let start = word.start, let end = word.end else { return nil }
            let text = (word.word ?? word.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : TranscriptWord(text: text, start: start, end: end, confidence: word.probability)
        }
    }

    /// whisper.cpp stores milliseconds and sub-word tokens; a token with a leading space starts a word.
    private static func cppWords(_ segment: WhisperFile.CppSegment) -> [TranscriptWord] {
        let span = TimeSpan(start: segment.offsets.from / 1000, end: segment.offsets.to / 1000)
        var words: [TranscriptWord] = []
        for token in segment.tokens ?? [] {
            guard let offsets = token.offsets, !token.text.hasPrefix("[_") else { continue }
            let text = token.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if token.text.hasPrefix(" ") || words.isEmpty {
                words.append(TranscriptWord(text: text, start: offsets.from / 1000, end: offsets.to / 1000))
            } else {
                words[words.count - 1].text += text
                words[words.count - 1].end = max(words[words.count - 1].end, offsets.to / 1000)
            }
        }
        // Tokens cut inside a multi-byte Polish letter decode to U+FFFD: use the segment text instead.
        if words.isEmpty || words.contains(where: { $0.text.contains("\u{FFFD}") }) {
            return TranscriptAligner.spread(segment.text, over: span)
        }
        return words
    }

    /// Ordered, non-overlapping words with a positive length.
    static func normalized(_ words: [TranscriptWord]) -> [TranscriptWord] {
        var result = words.sorted { $0.start < $1.start }
        for index in result.indices {
            if index + 1 < result.count { result[index].end = min(result[index].end, result[index + 1].start) }
            result[index].end = max(result[index].end, result[index].start + 0.02)
        }
        return result
    }
}
