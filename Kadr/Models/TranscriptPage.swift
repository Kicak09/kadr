import Foundation

/// The text of one recording or commentary, divided once and not with every tick of the playhead.
struct TranscriptPage: Sendable, Equatable {
    struct Sentence: Sendable, Equatable, Identifiable {
        var words: [TranscriptWord]
        /// Words no shot of the film shows, by their place in the sentence
        var outside: Set<Int> = []
        /// Shortened or restored pauses, by the word they stand in front of
        var pauses: [Int: [SpokenPause]] = [:]
        var id: UUID { words[0].id }
        /// What the captions show of it
        var shown: [TranscriptWord] { words.filter { !$0.isCut && $0.isHidden != true } }
    }

    private(set) var words: [TranscriptWord] = []
    private(set) var sentences: [Sentence] = []
    private var places: [UUID: Int] = [:]
    /// Number of the sentence of every word
    private var owners: [Int] = []

    init() {}

    /// - Parameter shots: parts of the recording that are in the film; `nil` = all of it
    init(words: [TranscriptWord], shots: [TimeSpan]? = nil, pauses: [SpokenPause] = []) {
        self.words = words
        places = Dictionary(words.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let shown = shots.map { TimeSpan.union($0) }
        var current = Sentence(words: [])
        var (shot, pause) = (0, 0)
        for (index, word) in words.enumerated() {
            if let shown {
                while shot < shown.count, shown[shot].end <= word.start { shot += 1 }
                if shot == shown.count || shown[shot].start >= word.end { current.outside.insert(current.words.count) }
            }
            // A pause between cut words goes with them; there is nothing to bring back.
            while pause < pauses.count, pauses[pause].span.start + pauses[pause].span.duration / 2 < (word.start + word.end) / 2 {
                if !word.isCut, index == 0 || !words[index - 1].isCut, !current.outside.contains(current.words.count) { current.pauses[current.words.count, default: []].append(pauses[pause]) }
                pause += 1
            }
            current.words.append(word)
            owners.append(sentences.count)
            if word.text.last.map({ ".?!…".contains($0) }) ?? false || current.words.count >= 40 {
                sentences.append(current)
                current = Sentence(words: [])
            }
        }
        if !current.words.isEmpty { sentences.append(current) }
    }

    func sentence(with word: UUID) -> Sentence? { places[word].map { sentences[owners[$0]] } }

    /// All words between two of them, whichever comes first
    func words(from: UUID, to: UUID) -> [TranscriptWord] {
        guard let a = places[from], let b = places[to] else { return [] }
        return Array(words[min(a, b)...max(a, b)])
    }

    /// The word that is spoken at a moment of the recording, and the sentence it belongs to
    func reading(at time: Double) -> (sentence: UUID, word: UUID?)? {
        var (low, high) = (0, words.count)
        while low < high {
            let middle = (low + high) / 2
            if words[middle].start <= time { low = middle + 1 } else { high = middle }
        }
        guard low > 0 else { return nil }
        return (sentences[owners[low - 1]].id, time < words[low - 1].end ? words[low - 1].id : nil)
    }

    /// The next word that is in the captions
    func nextShown(after word: UUID) -> UUID? {
        guard let place = places[word] else { return nil }
        return words[(place + 1)...].first { !$0.isCut && $0.isHidden != true }?.id
    }

    var doubts: Int { words.reduce(0) { $0 + ($1.isDoubtful ? 1 : 0) } }

    /// The next word the recogniser was not sure of; after the last one the first again
    func nextDoubt(after word: UUID?) -> UUID? {
        let place = word.flatMap { places[$0] }.map { $0 + 1 } ?? 0
        return (words[place...].first(where: \.isDoubtful) ?? words[..<place].first(where: \.isDoubtful))?.id
    }

    /// First words of every place where the text was said
    /// - Parameter plain: the words without accents, `nil` = made here
    func hits(_ query: String, plain: [String]? = nil) -> [UUID] {
        let plain = plain ?? plainWords
        let wanted = Self.plain(query).split(separator: " ").map(String.init)
        guard let last = wanted.last, words.count >= wanted.count else { return [] }
        return (0...(words.count - wanted.count)).filter { start in
            wanted.dropLast().enumerated().allSatisfy { plain[start + $0.offset] == $0.element } && plain[start + wanted.count - 1].hasPrefix(last)
        }.map { words[$0].id }
    }

    var plainWords: [String] { words.map { Self.plain($0.text) } }

    private static func plain(_ text: String) -> String {
        String(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pl_PL")).map { $0.isLetter || $0.isNumber ? $0 : " " }).trimmingCharacters(in: .whitespaces)
    }
}

/// Keeps the divided text until its words, shots or pauses change.
final class TranscriptPageMemo {
    private(set) var page = TranscriptPage()
    /// How often the text was divided, for the tests
    private(set) var divisions = 0
    private var shots: [TimeSpan]?
    private var pauses: [SpokenPause] = []
    private var plain: (division: Int, words: [String])?
    private var found: (query: String, division: Int, hits: [UUID])?

    func page(words: [TranscriptWord], shots: [TimeSpan]?, pauses: [SpokenPause]) -> TranscriptPage {
        if words != page.words || shots != self.shots || pauses != self.pauses {
            page = TranscriptPage(words: words, shots: shots, pauses: pauses)
            (self.shots, self.pauses) = (shots, pauses)
            divisions += 1
        }
        return page
    }

    func hits(_ query: String) -> [UUID] {
        if let found, found.query == query, found.division == divisions { return found.hits }
        guard !query.isEmpty else { return [] }
        if plain?.division != divisions { plain = (divisions, page.plainWords) }
        let hits = page.hits(query, plain: plain?.words)
        found = (query, divisions, hits)
        return hits
    }
}

/// Where the words of a sentence stand on the screen
struct WordLines: Equatable {
    private(set) var frames: [CGRect] = []
    private(set) var height: CGFloat = 0
    static let spacing: CGFloat = 2

    init(widths: [CGFloat], width: CGFloat, line: CGFloat) {
        var (x, y) = (CGFloat(0), CGFloat(0))
        for word in widths {
            if x > 0, x + word > width { (x, y) = (0, y + line + Self.spacing) }
            frames.append(CGRect(x: x, y: y, width: word, height: line))
            x += word + Self.spacing
        }
        height = y + line
    }

    /// What was touched; half of a gap belongs to each neighbour
    func hit(_ point: CGPoint) -> Int? { frames.firstIndex { $0.insetBy(dx: -Self.spacing / 2, dy: -Self.spacing / 2).contains(point) } }

    /// For a finger that has left the words: the closest one in the closest line
    func nearest(to point: CGPoint) -> Int? {
        func distance(_ frame: CGRect) -> (CGFloat, CGFloat) {
            (max(0, frame.minY - point.y, point.y - frame.maxY), max(0, frame.minX - point.x, point.x - frame.maxX))
        }
        return frames.indices.min { distance(frames[$0]) < distance(frames[$1]) }
    }

    /// Height of the tools for a selection: under it, above it, or at the lower edge when it fills the page or has left it
    static func barPlace(for chosen: CGRect?, page: CGFloat, bar: CGFloat, gap: CGFloat = 6) -> CGFloat {
        let resting = max(0, page - bar - gap)
        guard let chosen, chosen.maxY > 0, chosen.minY < page else { return resting }
        if chosen.maxY + gap + bar <= page { return chosen.maxY + gap }
        return chosen.minY - gap - bar >= 0 ? chosen.minY - gap - bar : resting
    }
}

/// Another text for spoken words. What was not touched keeps its exact time.
enum WordRewrite {
    /// Old words and the new ones in their place
    struct Part: Equatable { var old: Range<Int>; var new: Range<Int> }

    static func parts(_ old: [String], _ new: [String]) -> [Part] {
        let (a, b) = (old.map(key), new.map(key))
        // Longest common run of words, from the end
        var length = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() { for j in b.indices.reversed() { length[i][j] = a[i] == b[j] ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1]) } }
        var parts: [Part] = []
        var (i, j, from) = (0, 0, (0, 0))
        var early: Int?
        func close() {
            defer { from = (i, j) }
            guard from.0 < i || from.1 < j else { return }
            if from.0 == i {
                // Only added: the neighbour in front shares its time, at the very beginning the one behind.
                if parts.isEmpty { early = from.1 } else { parts[parts.count - 1].new = parts[parts.count - 1].new.lowerBound..<j }
            } else { parts.append(Part(old: from.0..<i, new: from.1..<j)) }
        }
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                close()
                parts.append(Part(old: i..<(i + 1), new: (early ?? j)..<(j + 1)))
                (i, j, early) = (i + 1, j + 1, nil)
                from = (i, j)
            } else if length[i + 1][j] >= length[i][j + 1] { i += 1 } else { j += 1 }
        }
        (i, j) = (a.count, b.count)
        close()
        return parts
    }

    /// - Returns: the whole list with the new words, `nil` when these words are not in it
    static func apply(_ text: String, to ids: [UUID], in list: [TranscriptWord]) -> [TranscriptWord]? {
        let wanted = Set(ids)
        let places = list.indices.filter { wanted.contains(list[$0].id) }
        guard !places.isEmpty else { return nil }
        let new = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var changed: [Int: [TranscriptWord]] = [:]
        for part in parts(places.map { list[$0].text }, new) {
            let old = part.old.map { places[$0] }
            let texts = Array(new[part.new])
            guard !texts.isEmpty else {
                // Out of the captions; the voice stays and can still be cut.
                for place in old { changed[place] = [list[place]]; changed[place]?[0].isHidden = true }
                continue
            }
            for (offset, place) in old.enumerated() {
                var word = list[place]
                guard offset < texts.count else { changed[place] = []; continue }
                word.text = texts[offset]
                if offset == texts.count - 1, let last = old.last, last > place, !list[place...last].contains(where: \.isCut) {
                    // Fewer words than before leave their time to the last one, but never over a cut.
                    word.end = list[last].end
                }
                guard offset == old.count - 1, texts.count > old.count else { changed[place] = [word]; continue }
                // More words share the time of the last one by their length.
                let shares = texts[offset...].map { Double($0.count + 1) }
                let (total, duration) = (shares.reduce(0, +), word.end - word.start)
                var time = word.start
                changed[place] = zip(texts[offset...], shares).enumerated().map { number, entry in
                    var piece = number == 0 ? word : TranscriptWord(text: entry.0, start: time, end: time)
                    (piece.start, piece.end) = (time, time + duration * entry.1 / total)
                    time = piece.end
                    return piece
                }
            }
        }
        return list.indices.flatMap { place -> [TranscriptWord] in
            guard wanted.contains(list[place].id) else { return [list[place]] }
            // Somebody has read it.
            return (changed[place] ?? [list[place]]).map { var word = $0; word.confidence = nil; return word }
        }
    }

    /// The last word that was exchanged for another one, for correcting it everywhere
    static func exchanged(_ old: [String], by text: String) -> (old: String, new: String)? {
        let new = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return parts(old, new).last { $0.old.count == 1 && $0.new.count == 1 && key(old[$0.old.lowerBound]) != key(new[$0.new.lowerBound]) }.map { (old[$0.old.lowerBound], new[$0.new.lowerBound]) }
    }

    private static func key(_ text: String) -> String {
        let core = FillerDetector.normalize(text)
        return core.isEmpty ? text : core
    }
}
