import Foundation

/// A long sentence takes several subtitles, but only a whole one can be translated well: the pieces go together to the translator and are divided again afterwards.
enum WholeSentences {
    static func groups(_ cues: [CaptionCue]) -> [Range<Int>] {
        var groups: [Range<Int>] = [], start = 0, length = 0
        for index in cues.indices {
            length += cues[index].text.count
            let last = cues[index].text.last { !"\"”»)".contains($0) }
            let isEnd = last.map { ".!?…".contains($0) } ?? true
            // A pause of a second and a half ends a thought as well, and so does its length where nobody has written a full stop.
            let isPause = index + 1 < cues.count && cues[index + 1].start - cues[index].end > 1.5
            if isEnd || isPause || length > 320 || index + 1 == cues.count {
                groups.append(start..<index + 1)
                (start, length) = (index + 1, 0)
            }
        }
        return groups
    }

    /// Divides a text between subtitles in the proportions of the original, best behind a comma.
    static func divide(_ text: String, by lengths: [Int]) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard lengths.count > 1, words.count >= lengths.count else { return [text] + Array(repeating: "", count: max(0, lengths.count - 1)) }
        let all = Double(max(1, lengths.reduce(0, +))), total = Double(words.reduce(0) { $0 + $1.count + 1 })
        var lines: [String] = [], from = 0, wanted = 0.0
        for (index, length) in lengths.enumerated() {
            wanted += Double(length) / all * total
            let left = lengths.count - index - 1
            guard left > 0 else { lines.append(words[from...].joined(separator: " ")); break }
            var best = from + 1, least = Double.infinity, sum = Double(words[..<from].reduce(0) { $0 + $1.count + 1 })
            for end in (from + 1)...(words.count - left) {
                sum += Double(words[end - 1].count + 1)
                let isGood = words[end - 1].last.map { ",;:–—.".contains($0) } ?? false
                let distance = abs(sum - wanted) - (isGood ? 12 : 0)
                if distance < least { (best, least) = (end, distance) }
            }
            lines.append(words[from..<best].joined(separator: " "))
            from = best
        }
        return lines
    }

    @MainActor static func translate(_ cues: [CaptionCue], to language: String) async throws -> (cues: [CaptionCue], lines: [String]) {
        struct Answer: Decodable { var texts: [String] }
        let groups = groups(cues)
        let texts = try await Host.ask("translate", ["texts": groups.map { cues[$0].map(\.text).joined(separator: " ") }, "to": language], as: Answer.self).texts
        guard texts.count == groups.count else { throw Host.Failure(errorDescription: "Tłumaczenie się nie udało. Spróbuj ponownie.") }
        let lines = zip(groups, texts).flatMap { divide($1, by: cues[$0].map(\.text.count)) }
        let kept = zip(cues, lines).filter { !$1.isEmpty }
        return (kept.map(\.0), kept.map(\.1))
    }
}
