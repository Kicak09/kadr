import Foundation

/// A run of words that belongs together: a sentence, or speech between two longer pauses.
struct SpokenPhrase: Sendable, Equatable {
    var words: [TranscriptWord]
    /// Silence before the first word; large for the first phrase.
    var pauseBefore: Double

    var start: Double { words[0].start }
    var end: Double { words[words.count - 1].end }
    var text: String { words.map(\.text).joined(separator: " ") }
    var endsSentence: Bool { words[words.count - 1].text.last.map { ".?!…\"”".contains($0) } ?? false }
    var tokens: [String] { words.map { FillerDetector.normalize($0.text) }.filter { !$0.isEmpty } }

    /// Words that were cut out are not part of any phrase.
    static func split(_ words: [TranscriptWord], pause: Double = 0.8) -> [SpokenPhrase] {
        var result: [SpokenPhrase] = []
        var current: [TranscriptWord] = []
        var pauseBefore = 10.0
        for word in words where !word.isCut {
            if let last = current.last {
                let ends = last.text.last.map { ".?!…".contains($0) } ?? false
                if ends || word.start - last.end > pause || current.count >= 45 {
                    result.append(SpokenPhrase(words: current, pauseBefore: pauseBefore))
                    pauseBefore = max(0, word.start - last.end)
                    current = []
                }
            }
            current.append(word)
        }
        if !current.isEmpty { result.append(SpokenPhrase(words: current, pauseBefore: pauseBefore)) }
        return result
    }
}

/// A part of a long recording that works on its own as a short film.
struct Highlight: Sendable, Equatable, Identifiable {
    enum Reason: String, Sendable, CaseIterable { case question, promise, number, direct, lively, focused, complete }

    /// Source time
    var span: TimeSpan
    /// Length after cuts
    var duration: Double
    var title: String
    /// 0...100
    var score: Int
    var reasons: [Reason]
    /// Where it began when it was found; its edges may be moved.
    var found: Double?
    /// Chosen in the text, not found by the app
    var isOwn = false
    var id: Double { found ?? span.start }
}

/// Finds the best parts of a transcript. Everything is computed from the words and the loudness on the iPad.
enum HighlightFinder {
    private struct Scored {
        var phrase: SpokenPhrase
        var hook: Double
        var value: Double
        var reasons: Set<Highlight.Reason>
        /// Starts with a word that refers to what was said before.
        var isDependent: Bool
        var topics: Set<String>
    }

    private static let questions: Set<String> = ["dlaczego", "czemu", "jak", "co", "czy", "kiedy", "ile", "który", "która", "które", "kto", "skąd", "gdzie"]
    private static let promises = ["najważniejsz", "najwięks", "najczęst", "najlepsz", "najgorsz", "błąd", "błęd", "sekret", "prawda", "problem", "nigdy", "zawsze", "nikt", "każd",
                                   "pamięta", "wyobraź", "zobacz", "sprawdź", "sposób", "sposob", "wskazówk", "uwaga", "musisz", "warto", "okazuj", "odkry", "zmieni", "różnic", "przestań", "zacznij"]
    private static let direct: Set<String> = ["ty", "ci", "cię", "ciebie", "tobie", "twój", "twoja", "twoje", "twojej", "twoim", "możesz", "musisz", "masz", "chcesz", "robisz", "wiesz", "jesteś", "zrób"]
    private static let dependent: Set<String> = ["i", "a", "ale", "więc", "bo", "oraz", "albo", "że", "który", "która", "które", "on", "ona", "ono", "oni", "one", "to", "ten", "ta", "te", "tego", "tym",
                                                 "wtedy", "potem", "dlatego", "natomiast", "też", "także", "czyli", "no", "zatem", "jednak"]
    private static let common: Set<String> = ["jest", "są", "był", "była", "było", "były", "będzie", "może", "tylko", "bardzo", "kiedy", "tego", "temu", "który", "która", "które", "także", "przez",
                                              "jeszcze", "wszystko", "teraz", "tutaj", "właśnie", "jakby", "sobie", "mnie", "żeby", "gdzie", "tylko", "nawet", "czyli", "trochę", "można", "mają", "swoje", "takie", "taki", "taka"]

    /// - Parameters:
    ///   - envelope: loudness of the same recording in the same time, if known
    ///   - length: wanted length in seconds after cuts
    static func find(in words: [TranscriptWord], cuts: [TimeSpan] = [], envelope: EnergyEnvelope? = nil,
                     length: ClosedRange<Double>, limit: Int = 8) -> [Highlight] {
        let phrases = SpokenPhrase.split(words)
        guard !phrases.isEmpty else { return [] }
        let scored = score(phrases, envelope: envelope)
        let removed = TimeSpan.union(cuts)
        func kept(_ span: TimeSpan) -> Double { span.subtracting(removed).reduce(0) { $0 + $1.duration } }

        var candidates: [Highlight] = []
        for first in scored.indices where !scored[first].isDependent || scored[first].phrase.pauseBefore > 1.5 {
            var values = 0.0
            var seconds = 0.0
            var topics: [String: Int] = [:]
            var best: Highlight?
            for last in first..<scored.count {
                let item = scored[last]
                // A long silence is a change of subject.
                if last > first, item.phrase.pauseBefore > 6 { break }
                values += item.value * item.phrase.words.count.asDouble
                seconds += item.phrase.words.count.asDouble
                for topic in item.topics { topics[topic, default: 0] += 1 }
                let span = TimeSpan(start: scored[first].phrase.start, end: item.phrase.end)
                let duration = kept(span)
                if duration > length.upperBound { break }
                guard duration >= length.lowerBound, item.phrase.endsSentence || last == scored.count - 1 || scored[last + 1].phrase.pauseBefore > 1 else { continue }

                var reasons = scored[first].reasons
                // One subject: the same meaningful words return.
                let returning = topics.values.filter { $0 >= 2 }.count
                let focus = min(1, returning.asDouble / 3)
                if focus >= 1 { reasons.insert(.focused) }
                let nextPause = last + 1 < scored.count ? scored[last + 1].phrase.pauseBefore : 10
                let ending = (item.phrase.endsSentence ? 0.6 : 0) + min(nextPause, 1.2) / 1.2 * 0.4
                if ending > 0.75 { reasons.insert(.complete) }
                let opening = scored[first].hook + (scored[first].phrase.pauseBefore > 0.6 ? 0.1 : 0)
                let total = 0.42 * min(opening, 1) + 0.28 * min(values / max(seconds, 1), 1) + 0.15 * focus + 0.15 * ending
                let highlight = Highlight(span: span, duration: duration, title: title(of: scored[first].phrase), score: Int((total * 100).rounded()),
                                          reasons: Highlight.Reason.allCases.filter(reasons.contains))
                if highlight.score > best?.score ?? -1 { best = highlight }
            }
            if let best { candidates.append(best) }
        }

        // The best ones that do not overlap.
        var chosen: [Highlight] = []
        for candidate in candidates.sorted(by: { ($0.score, -$0.span.start) > ($1.score, -$1.span.start) }) where chosen.count < limit {
            if chosen.allSatisfy({ candidate.span.start >= $0.span.end || candidate.span.end <= $0.span.start }) { chosen.append(candidate) }
        }
        return chosen
    }

    /// One sentence more or less at the beginning or the end.
    static func moved(_ highlight: Highlight, atStart: Bool, by step: Int, in words: [TranscriptWord], cuts: [TimeSpan] = []) -> Highlight? {
        moved(highlight, atStart: atStart, by: step, phrases: SpokenPhrase.split(words), cuts: cuts)
    }

    static func moved(_ highlight: Highlight, atStart: Bool, by step: Int, phrases: [SpokenPhrase], cuts: [TimeSpan] = []) -> Highlight? {
        guard let first = phrases.lastIndex(where: { $0.start <= highlight.span.start + 0.05 }), let last = phrases.firstIndex(where: { $0.end >= highlight.span.end - 0.05 }) else { return nil }
        let (from, to) = atStart ? (first + step, last) : (first, last + step)
        guard phrases.indices.contains(from), phrases.indices.contains(to), from <= to else { return nil }
        var result = highlight
        result.found = highlight.id
        result.span = TimeSpan(start: phrases[from].start, end: phrases[to].end)
        result.duration = result.span.subtracting(TimeSpan.union(cuts)).reduce(0) { $0 + $1.duration }
        if atStart { result.title = title(of: phrases[from]) }
        return result
    }

    /// A part somebody chose word by word. `nil` when nothing of it is in the film.
    static func own(_ words: [TranscriptWord], cuts: [TimeSpan] = []) -> Highlight? {
        let heard = words.filter { !$0.isCut }
        guard let first = heard.first, let last = heard.last else { return nil }
        let span = TimeSpan(start: first.start, end: last.end)
        let duration = span.subtracting(cuts).reduce(0) { $0 + $1.duration }
        return Highlight(span: span, duration: duration, title: title(of: SpokenPhrase(words: heard, pauseBefore: 0)), score: 0, reasons: [], isOwn: true)
    }

    private static func score(_ phrases: [SpokenPhrase], envelope: EnergyEnvelope?) -> [Scored] {
        let loudness = phrases.map { phrase in envelope.map { mean($0, TimeSpan(start: phrase.start, end: phrase.end)) } ?? 0 }
        let usual = loudness.sorted()[loudness.count / 2]
        return zip(phrases, loudness).map { phrase, level in
            let tokens = phrase.tokens
            var reasons: Set<Highlight.Reason> = []
            var hook = 0.12
            let isQuestion = phrase.words.last?.text.contains("?") ?? false
            if isQuestion || tokens.first.map(questions.contains) ?? false { hook += 0.34; reasons.insert(.question) }
            if tokens.contains(where: { token in promises.contains { token.hasPrefix($0) } }) { hook += 0.32; reasons.insert(.promise) }
            if tokens.contains(where: { $0.contains(where: \.isNumber) }) { hook += 0.16; reasons.insert(.number) }
            if tokens.contains(where: direct.contains) { hook += 0.18; reasons.insert(.direct) }
            // Short openings are understood at once.
            if (4...14).contains(tokens.count) { hook += 0.1 }
            if envelope != nil, level - usual > 1.5 { hook += 0.1; reasons.insert(.lively) }

            let fillers = tokens.filter { (FillerDetector.defaultPolishFillers + FillerDetector.phrases).contains($0) }.count.asDouble
            let pace = tokens.count.asDouble / max(phrase.end - phrase.start, 0.3)
            let topics = Set(tokens.filter { $0.count >= 5 && !common.contains($0) }.map { String($0.prefix(5)) })
            var value = 0.35 + min(topics.count.asDouble / max(tokens.count.asDouble, 1), 0.5) * 0.7
            value += min(max((pace - 1.6) / 2, 0), 1) * 0.2 + min(max((level - usual) / 6, -0.2), 0.2)
            value -= fillers / max(tokens.count.asDouble, 1)
            return Scored(phrase: phrase, hook: hook, value: max(value, 0), reasons: reasons,
                          isDependent: tokens.first.map(dependent.contains) ?? true, topics: topics)
        }
    }

    private static func mean(_ envelope: EnergyEnvelope, _ span: TimeSpan) -> Double {
        let first = min(max(Int(span.start / envelope.hop), 0), envelope.rms.count)
        let last = min(max(Int(span.end / envelope.hop), first), envelope.rms.count)
        guard last > first else { return -60 }
        let power = envelope.rms[first..<last].reduce(0.0) { $0 + Double($1) * Double($1) } / Double(last - first)
        return 10 * log10(max(power, 1e-9))
    }

    private static func title(of phrase: SpokenPhrase) -> String {
        var title = ""
        for word in phrase.words {
            if title.count + word.text.count > 52 { return title.trimmingCharacters(in: .punctuationCharacters) + "…" }
            title += (title.isEmpty ? "" : " ") + word.text
        }
        return title
    }
}

private extension Int { var asDouble: Double { Double(self) } }

// MARK: - Takes

/// The same sentence said more than once, in one recording or in several.
struct TakeGroup: Sendable, Equatable, Identifiable {
    struct Take: Sendable, Equatable, Identifiable {
        var mediaID: UUID
        var words: [TranscriptWord]
        var score: Double
        var id: UUID { words[0].id }
        var start: Double { words[0].start }
        var end: Double { words[words.count - 1].end }
        var text: String { words.map(\.text).joined(separator: " ") }
    }

    var takes: [Take]
    /// Index of the suggested take
    var best: Int
    var id: UUID { takes[0].id }
}

enum TakeFinder {
    /// - Parameter sources: transcripts in the order of the film
    static func groups(in sources: [(mediaID: UUID, words: [TranscriptWord])], fillers: [String]) -> [TakeGroup] {
        struct Entry { var mediaID: UUID; var phrase: SpokenPhrase; var tokens: [String] }
        let fillerIDs = sources.map { FillerDetector.matches(in: $0.words, fillers: fillers) }
        var entries: [Entry] = []
        for (index, source) in sources.enumerated() {
            for phrase in SpokenPhrase.split(source.words, pause: 0.7) {
                let tokens = phrase.words.filter { !fillerIDs[index].contains($0.id) }.map { FillerDetector.normalize($0.text) }.filter { !$0.isEmpty }
                if !tokens.isEmpty { entries.append(Entry(mediaID: source.mediaID, phrase: phrase, tokens: tokens)) }
            }
        }
        var used = Set<Int>()
        var result: [TakeGroup] = []
        for first in entries.indices where !used.contains(first) {
            var members = [first]
            var next = first + 1
            // People repeat a sentence soon, sometimes after a remark or two.
            while next < entries.count, next - members[members.count - 1] <= 4 {
                if !used.contains(next), members.contains(where: { isSame(entries[$0].tokens, entries[next].tokens, areNeighbours: next - $0 == 1) }) { members.append(next) }
                next += 1
            }
            guard members.count > 1 else { continue }
            used.formUnion(members)
            let longest = members.map { entries[$0].tokens.count }.max() ?? 1
            let takes = members.enumerated().map { order, index -> TakeGroup.Take in
                let entry = entries[index]
                let completeness = Double(entry.tokens.count) / Double(longest)
                let hesitation = Double(entry.phrase.words.count - entry.tokens.count) / Double(entry.phrase.words.count)
                let gaps = zip(entry.phrase.words, entry.phrase.words.dropFirst()).filter { $1.start - $0.end > 0.35 }.count
                // The last take is usually the one the speaker was happy with.
                let recency = Double(order) / Double(members.count - 1)
                let score = completeness * 0.55 + (1 - hesitation) * 0.15 + (entry.phrase.endsSentence ? 0.1 : 0) + recency * 0.12 + max(0, 0.08 - Double(gaps) * 0.04)
                return TakeGroup.Take(mediaID: entry.mediaID, words: entry.phrase.words, score: score)
            }
            let best = takes.indices.max { takes[$0].score < takes[$1].score } ?? 0
            result.append(TakeGroup(takes: takes, best: best))
        }
        return result
    }

    /// Most words agree in the same order; or a neighbour that broke off after a few words.
    static func isSame(_ a: [String], _ b: [String], areNeighbours: Bool) -> Bool {
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        if areNeighbours, short.count >= 2, short.count < long.count, zip(short, long).allSatisfy(isSimilar) { return true }
        guard short.count >= 3 else { return false }
        let common = Double(longestCommon(short, long))
        return common / Double(short.count) >= 0.72 && common / Double(long.count) >= 0.5
    }

    /// Endings change in Polish, and recognition may write a word in two ways.
    private static func isSimilar(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let shared = zip(a, b).prefix { $0 == $1 }.count
        return shared >= 4 && max(a.count, b.count) - shared <= 3
    }

    private static func longestCommon(_ a: [String], _ b: [String]) -> Int {
        var row = [Int](repeating: 0, count: b.count + 1)
        for word in a {
            var diagonal = 0
            for index in b.indices {
                let above = row[index + 1]
                row[index + 1] = isSimilar(word, b[index]) ? diagonal + 1 : max(above, row[index])
                diagonal = above
            }
        }
        return row[b.count]
    }
}
