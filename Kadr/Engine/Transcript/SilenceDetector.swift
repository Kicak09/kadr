import Foundation

/// Loudness over time: one RMS value per hop.
struct EnergyEnvelope: Codable, Sendable, Equatable {
    var hop: Double
    var rms: [Float]

    var duration: Double { Double(rms.count) * hop }

    func window(_ start: Double, _ length: Double) -> EnergyEnvelope? {
        let first = max(0, Int(start / hop))
        let last = min(rms.count, Int((start + length) / hop))
        return last - first > 20 ? EnergyEnvelope(hop: hop, rms: Array(rms[first..<last])) : nil
    }

    /// Level of the speech alone. In a day-long recording most of the time is silence.
    func percentile(_ q: Double, in spans: [TimeSpan]) -> Double {
        let part = spans.flatMap { span -> ArraySlice<Float> in
            let first = min(rms.count, max(0, Int(span.start / hop)))
            return rms[first..<max(first, min(rms.count, Int(span.end / hop)))]
        }
        return part.count > 50 ? EnergyEnvelope(hop: hop, rms: part).percentile(q) : percentile(q)
    }

    init(hop: Double, rms: [Float]) {
        self.hop = hop
        self.rms = rms
    }

    init(samples: [Float], sampleRate: Double, hop: Double = 0.01) {
        var accumulator = EnergyAccumulator(sampleRate: sampleRate, hop: hop)
        accumulator.append(samples)
        self = accumulator.finish()
    }

    /// Mean level of a part, in dB
    func level(from start: Double, to end: Double) -> Double {
        let part = rms[min(max(0, Int(start / hop)), rms.count)..<min(max(0, Int(start / hop), Int(end / hop)), rms.count)]
        return part.isEmpty ? -120 : 10 * log10(max(part.reduce(0) { $0 + Double($1) * Double($1) } / Double(part.count), 1e-12))
    }

    func decibels(_ index: Int) -> Double { 20 * log10(max(Double(rms[index]), 1e-6)) }

    /// Value at quantile `q` of the loudness distribution, in dB.
    func percentile(_ q: Double) -> Double {
        guard !rms.isEmpty else { return -120 }
        let sorted = rms.sorted()
        let index = min(sorted.count - 1, max(0, Int(q * Double(sorted.count - 1))))
        return 20 * log10(max(Double(sorted[index]), 1e-6))
    }
}

/// Builds an envelope from streamed buffers, so a long film never sits in memory.
struct EnergyAccumulator {
    let hop: Double
    private let samplesPerHop: Double
    private var sum = 0.0
    private var count = 0
    private var total = 0
    private var rms: [Float] = []

    init(sampleRate: Double, hop: Double = 0.01) {
        self.hop = hop
        samplesPerHop = max(1, sampleRate * hop)
    }

    mutating func append(_ samples: some Sequence<Float>) {
        for sample in samples {
            sum += Double(sample) * Double(sample)
            count += 1
            total += 1
            // Boundary from the running total: no drift when a hop is not a whole number of samples.
            if Double(total) >= Double(rms.count + 1) * samplesPerHop { flush() }
        }
    }

    private mutating func flush() {
        rms.append(Float((sum / Double(max(count, 1))).squareRoot()))
        sum = 0
        count = 0
    }

    mutating func finish() -> EnergyEnvelope {
        if count > 0 { flush() }
        return EnergyEnvelope(hop: hop, rms: rms)
    }
}

/// Energy based voice activity detection with an adaptive threshold.
enum SilenceDetector {
    struct Configuration: Sendable {
        /// Position of the threshold between noise floor (0) and speech level (1).
        var sensitivity = 0.35
        var minimumSpeech = 0.09
        /// Gaps shorter than this are part of speech (plosives, word joints).
        var bridge = 0.12
    }

    static func speech(in envelope: EnergyEnvelope, configuration: Configuration = Configuration()) -> [TimeSpan] {
        guard !envelope.rms.isEmpty else { return [] }
        let floor = envelope.percentile(0.10)
        var level = envelope.percentile(0.92)
        // Somebody who says three sentences in half an hour does not reach this share of the file.
        let rare = envelope.percentile(0.985)
        if level - floor < 12, rare - level > 8, envelope.duration > 20 { level = rare }
        // Digital silence, or one constant tone: there is nothing to separate.
        guard level > -60 else { return [] }
        guard level - floor > 6 else { return [TimeSpan(start: 0, end: envelope.duration)] }
        let open = max(floor + (level - floor) * configuration.sensitivity, level - 38)
        let close = open - min(3, (level - floor) * 0.1)

        var spans: [TimeSpan] = []
        var start: Double?
        for index in envelope.rms.indices {
            let value = envelope.decibels(index)
            let time = Double(index) * envelope.hop
            if start == nil, value >= open {
                start = time
            } else if let begun = start, value < close {
                spans.append(TimeSpan(start: begun, end: time))
                start = nil
            }
        }
        if let begun = start { spans.append(TimeSpan(start: begun, end: envelope.duration)) }
        return TimeSpan.union(spans, joiningGap: configuration.bridge)
            .filter { $0.duration >= configuration.minimumSpeech }
    }

    /// Ranges to remove so that no pause is longer than `threshold`; `padding` is kept on both sides.
    static func pauseCuts(speech: [TimeSpan], duration: Double, settings: PauseSettings) -> [TimeSpan] {
        guard !speech.isEmpty else { return [] }
        var cuts: [TimeSpan] = []
        func consider(_ gap: TimeSpan, keepLeft: Bool, keepRight: Bool) {
            guard gap.duration > settings.threshold else { return }
            let cut = TimeSpan(start: gap.start + (keepLeft ? settings.padding : 0),
                               end: gap.end - (keepRight ? settings.padding : 0))
            if cut.duration > 0.04 { cuts.append(cut) }
        }
        consider(TimeSpan(start: 0, end: speech[0].start), keepLeft: false, keepRight: true)
        for (current, next) in zip(speech, speech.dropFirst()) {
            consider(TimeSpan(start: current.end, end: next.start), keepLeft: true, keepRight: true)
        }
        consider(TimeSpan(start: speech[speech.count - 1].end, end: duration), keepLeft: true, keepRight: false)
        return cuts
    }

    /// Speech windows from a transcript, for files whose audio has not been analysed.
    static func speech(from words: [TranscriptWord]) -> [TimeSpan] {
        TimeSpan.union(words.map { TimeSpan(start: $0.start, end: $0.end) }, joiningGap: 0.12)
    }
}

/// Finds filler words and phrases.
enum FillerDetector {
    /// Sounds without a meaning
    static let defaultPolishFillers = ["yyy", "eee", "mmm", "yhm", "ee", "yy"]
    /// Real words that some people repeat. Only cut when asked for: "Czy wiesz, że" needs its verb.
    static let phrases = ["jakby", "no jakby", "że tak powiem", "wiesz", "tak naprawdę", "po prostu", "generalnie"]

    static func normalize(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    static func matches(in words: [TranscriptWord], fillers: [String]) -> Set<UUID> {
        let phrases = fillers.map { $0.split(whereSeparator: \.isWhitespace).map { normalize(String($0)) }.filter { !$0.isEmpty } }
            .filter { !$0.isEmpty }.sorted { $0.count > $1.count }
        let tokens = words.map { normalize($0.text) }
        var found: Set<UUID> = []
        var index = 0
        while index < tokens.count {
            let match = phrases.first { phrase in
                index + phrase.count <= tokens.count && zip(phrase, tokens[index...]).allSatisfy { isSame($0, $1) }
            }
            for offset in 0..<(match?.count ?? 0) { found.insert(words[index + offset].id) }
            index += max(1, match?.count ?? 1)
        }
        return found
    }

    /// Hesitations have no fixed length: "yyy" also matches "yyyyy" and "yy".
    private static func isSame(_ filler: String, _ token: String) -> Bool {
        if filler == token { return true }
        guard let letter = filler.first, "yemah".contains(letter), filler.count >= 2,
              filler.allSatisfy({ $0 == letter }) else { return false }
        return token.count >= 2 && token.allSatisfy { $0 == letter }
    }
}

/// Word times of the speech model are up to a tenth of a second off. A cut there clips a consonant.
enum WordEdges {
    /// Moves the borders between words to the quietest moment nearby.
    static func refined(_ words: [TranscriptWord], envelope: EnergyEnvelope, offset: Double = 0, reach: Double = 0.07) -> [TranscriptWord] {
        guard !envelope.rms.isEmpty else { return words }
        func quietest(from: Double, to: Double, near: Double) -> Double {
            let first = max(0, Int(((from + offset) / envelope.hop).rounded(.up)))
            let last = min(envelope.rms.count - 1, Int((to + offset) / envelope.hop))
            guard first <= last else { return near }
            let lowest = envelope.rms[first...last].min() ?? 0
            // Of equally quiet moments the one closest to the model's time.
            let candidates = (first...last).filter { envelope.rms[$0] <= lowest * 1.15 + 1e-6 }.map { Double($0) * envelope.hop - offset }
            return candidates.min { abs($0 - near) < abs($1 - near) } ?? near
        }
        var result = words
        for index in result.indices {
            let next = index + 1 < result.count ? result[index + 1].start : .infinity
            let word = result[index]
            if next - word.end < 0.06 {
                // Spoken without a break: one common border.
                let border = quietest(from: max(word.end - reach, word.start + 0.04), to: min(word.end + reach, result[index + 1].end - 0.04), near: word.end)
                result[index].end = border
                result[index + 1].start = border
            } else {
                result[index].end = quietest(from: max(word.end - reach / 2, word.start + 0.04), to: min(word.end + reach * 1.5, next), near: word.end)
            }
            let previous = index > 0 ? result[index - 1].end : 0
            if word.start - previous >= 0.06 {
                result[index].start = quietest(from: max(word.start - reach * 1.5, previous), to: min(word.start + reach / 2, result[index].end - 0.04), near: word.start)
            }
        }
        return result
    }
}
