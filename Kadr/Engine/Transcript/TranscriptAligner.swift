import Foundation

/// Gives times to pasted plain text, from voice activity alone or from Whisper's timestamps.
enum TranscriptAligner {
    private struct Token {
        var text: String
        /// Relative speaking time.
        var weight: Double
        /// Relative pause expected after the word.
        var pause: Double
    }

    // MARK: Text

    private static func tokens(in text: String) -> [Token] {
        var result: [Token] = []
        for paragraph in text.components(separatedBy: .newlines) {
            let words = paragraph.split(whereSeparator: \.isWhitespace).map(String.init)
            for word in words {
                guard word.contains(where: { $0.isLetter || $0.isNumber }) else {
                    // A free-standing dash belongs to the word before it.
                    if !result.isEmpty {
                        result[result.count - 1].text += " " + word
                        result[result.count - 1].pause = max(result[result.count - 1].pause, 1.2)
                    }
                    continue
                }
                result.append(Token(text: word, weight: weight(of: word), pause: pause(after: word)))
            }
            if !words.isEmpty, !result.isEmpty { result[result.count - 1].pause += 1.5 }
        }
        return result
    }

    /// Speaking time grows with syllables, and a little with consonants.
    static func weight(of word: String) -> Double {
        let letters = word.lowercased().filter { $0.isLetter || $0.isNumber }
        return Double(max(1, syllables(in: word))) + 0.12 * Double(letters.count)
    }

    /// Polish syllables: vowel groups, where "i" before a vowel only softens the consonant.
    static func syllables(in word: String) -> Int {
        let vowels: Set<Character> = ["a", "ą", "e", "ę", "i", "o", "ó", "u", "y"]
        let letters = Array(word.lowercased())
        var count = 0
        for (index, letter) in letters.enumerated() {
            if letter.isNumber { count += 2; continue }
            guard vowels.contains(letter) else { continue }
            let next = index + 1 < letters.count ? letters[index + 1] : " "
            let previous = index > 0 ? letters[index - 1] : " "
            if letter == "i", vowels.contains(next) { continue }
            if letter == "u", previous == "a" || previous == "e" { continue }  // "au", "eu"
            count += 1
        }
        return count
    }

    private static func pause(after word: String) -> Double {
        switch word.trimmingCharacters(in: CharacterSet(charactersIn: "\"”»)")).last {
        case ".", "!", "?", "…": 3
        case ",", ";", ":": 1.2
        case "–", "—", "-": 1.2
        default: 0
        }
    }

    /// Spreads text over one span in proportion to the length of the words.
    static func spread(_ text: String, over span: TimeSpan) -> [TranscriptWord] {
        place(tokens(in: text)[...], in: span)
    }

    private static func place(_ tokens: ArraySlice<Token>, in span: TimeSpan) -> [TranscriptWord] {
        guard !tokens.isEmpty, span.duration > 0 else { return [] }
        let total = tokens.reduce(0) { $0 + $1.weight }
        var cursor = span.start
        return tokens.map { token in
            let length = span.duration * token.weight / total
            defer { cursor += length }
            return TranscriptWord(text: token.text, start: cursor, end: cursor + length)
        }
    }

    // MARK: Voice activity alignment

    /// Distributes the text over the detected blocks of speech.
    ///
    /// Dynamic programming picks which words belong to which block: a block should hold as much text as
    /// its length suggests, and block borders should fall on punctuation.
    static func align(text: String, speech: [TimeSpan]) -> [TranscriptWord] {
        let tokens = tokens(in: text)
        var blocks = TimeSpan.union(speech)
        guard !tokens.isEmpty, !blocks.isEmpty else { return [] }

        // More blocks than words: join the blocks with the shortest gaps.
        while blocks.count > tokens.count {
            let gaps = zip(blocks, blocks.dropFirst()).map { $1.start - $0.end }
            let index = gaps.indices.min { gaps[$0] < gaps[$1] } ?? 0
            blocks[index].end = blocks[index + 1].end
            blocks.remove(at: index + 1)
        }

        let totalWeight = tokens.reduce(0) { $0 + $1.weight }
        let totalTime = blocks.reduce(0) { $0 + $1.duration }
        let rate = totalWeight / totalTime
        var prefix = [0.0]
        for token in tokens { prefix.append(prefix[prefix.count - 1] + token.weight) }

        let n = tokens.count
        let m = blocks.count
        // cost[j] = best cost of putting the first j words into the blocks seen so far
        var cost = [Double](repeating: .infinity, count: n + 1)
        cost[0] = 0
        var choice = [[Int32]](repeating: [Int32](repeating: 0, count: n + 1), count: m)
        var expectedEnd = 0.0
        var nearest = 0  // first word border inside the search window; only moves forward
        for (block, span) in blocks.enumerated() {
            let capacity = span.duration * rate
            expectedEnd += capacity
            var next = [Double](repeating: .infinity, count: n + 1)
            let isLast = block == m - 1
            // Only cuts near the expected position can win: keeps long films fast.
            let slack = max(40, capacity * 2)
            let lastEnd = n - (m - 1 - block)
            while nearest < n, prefix[nearest] < expectedEnd - slack { nearest += 1 }
            var end = isLast ? n : max(block + 1, nearest)
            while end <= lastEnd, isLast || prefix[end] <= expectedEnd + slack {
                defer { end += 1 }
                let border = isLast ? 0 : (tokens[end - 1].pause >= 1 ? 0 : 0.6) - min(tokens[end - 1].pause, 3) * 0.1
                var start = end - 1
                while start >= block {
                    let load = prefix[end] - prefix[start]
                    if cost[start] < .infinity {
                        let mismatch = (load - capacity) / (capacity.squareRoot() + 1)
                        let candidate = cost[start] + mismatch * mismatch + border
                        if candidate < next[end] {
                            next[end] = candidate
                            choice[block][end] = Int32(start)
                        }
                    }
                    if load > capacity * 4 + 60 { break }
                    start -= 1
                }
            }
            cost = next
        }
        guard cost[n] < .infinity else {
            return placeAcrossBlocks(tokens, blocks: blocks, totalWeight: totalWeight, totalTime: totalTime)
        }
        var borders = [n]
        for block in stride(from: m - 1, through: 0, by: -1) {
            borders.append(Int(choice[block][borders[borders.count - 1]]))
        }
        borders.reverse()
        return blocks.indices.flatMap { place(tokens[borders[$0]..<borders[$0 + 1]], in: blocks[$0]) }
    }

    /// Fallback for text far too long or short for the recording: one clock running over speech only.
    private static func placeAcrossBlocks(_ tokens: [Token], blocks: [TimeSpan], totalWeight: Double, totalTime: Double) -> [TranscriptWord] {
        func clock(_ spoken: Double) -> Double {
            var rest = spoken
            for block in blocks {
                if rest <= block.duration { return block.start + rest }
                rest -= block.duration
            }
            return blocks[blocks.count - 1].end
        }
        var used = 0.0
        return SubtitleParser.normalized(tokens.map { token in
            let start = clock(used / totalWeight * totalTime)
            used += token.weight
            return TranscriptWord(text: token.text, start: start, end: clock(used / totalWeight * totalTime))
        })
    }

    // MARK: Anchored alignment

    /// Joins the exact text of the user with the word times of a recogniser.
    ///
    /// Needleman-Wunsch alignment over words; similar words become anchors and the words between two
    /// anchors share the time between them.
    static func refine(text: String, anchors: [TranscriptWord]) -> [TranscriptWord] {
        let tokens = tokens(in: text)
        guard !tokens.isEmpty, let firstAnchor = anchors.first, let lastAnchor = anchors.last else { return [] }
        let user = tokens.map { Array(FillerDetector.normalize($0.text)) }
        let heard = anchors.map { Array(FillerDetector.normalize($0.text)) }
        let n = user.count
        let m = heard.count
        let gap = -0.55

        // A band around the diagonal keeps an hour of speech (~9000 words) within memory.
        let band = max(200, abs(n - m) + 200)
        let width = 2 * band + 1
        func column(_ i: Int, _ j: Int) -> Int? {
            let offset = j - i * m / max(n, 1) + band
            return offset >= 0 && offset < width ? offset : nil
        }
        var previous = [Double](repeating: -.infinity, count: width)
        var trace = [UInt8](repeating: 0, count: (n + 1) * width)  // 1 = match, 2 = extra user word, 3 = extra heard word
        for j in 0...m {
            if let c = column(0, j) { previous[c] = Double(j) * gap; trace[c] = 3 }
        }
        for i in 1...n {
            var current = [Double](repeating: -.infinity, count: width)
            let center = i * m / max(n, 1)
            for j in max(0, center - band)...min(m, center + band) {
                guard let c = column(i, j) else { continue }
                var best = -Double.infinity
                var move: UInt8 = 0
                if j > 0, let p = column(i - 1, j - 1), previous[p] > -.infinity {
                    let similarity = similarity(user[i - 1], heard[j - 1])
                    best = previous[p] + (similarity >= 0.5 ? 2 * similarity : -0.9)
                    move = 1
                }
                if let p = column(i - 1, j), previous[p] + gap > best { best = previous[p] + gap; move = 2 }
                if j > 0, let p = column(i, j - 1), current[p] + gap > best { best = current[p] + gap; move = 3 }
                current[c] = best
                trace[i * width + c] = move
            }
            previous = current
        }

        var matched = [Int?](repeating: nil, count: n)
        var i = n
        var j = m
        while i > 0 || j > 0 {
            guard let c = column(i, j) else { break }
            let move = i == 0 ? 3 : trace[i * width + c]
            if move == 1 {
                if similarity(user[i - 1], heard[j - 1]) >= 0.5 { matched[i - 1] = j - 1 }
                i -= 1
                j -= 1
            } else if move == 2 {
                i -= 1
            } else if move == 3, j > 0 {
                j -= 1
            } else {
                break
            }
        }

        var result: [TranscriptWord] = []
        var index = 0
        while index < n {
            if let anchor = matched[index] {
                result.append(TranscriptWord(text: tokens[index].text, start: anchors[anchor].start, end: anchors[anchor].end))
                index += 1
                continue
            }
            var end = index
            while end < n, matched[end] == nil { end += 1 }
            let run = tokens[index..<end]
            let left = result.last?.end ?? min(firstAnchor.start, max(0, (matched.lazy.compactMap { $0 }.first.map { anchors[$0].start } ?? lastAnchor.end) - Double(run.count) * 0.3))
            let right = end < n ? anchors[matched[end]!].start : max(lastAnchor.end, left + Double(run.count) * 0.12)
            let needed = Double(run.count) * 0.06
            if right - left < needed, let last = result.indices.last {
                // No room between the anchors: borrow half of the previous word.
                let borrowed = (result[last].start + result[last].end) / 2
                result[last].end = borrowed
                result += place(run, in: TimeSpan(start: borrowed, end: max(right, borrowed + needed)))
            } else {
                result += place(run, in: TimeSpan(start: left, end: max(right, left + needed)))
            }
            index = end
        }
        return SubtitleParser.normalized(result)
    }

    /// 1 = equal, 0 = nothing in common (normalised Levenshtein distance).
    static func similarity(_ a: [Character], _ b: [Character]) -> Double {
        if a == b { return 1 }
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let longest = max(a.count, b.count)
        guard abs(a.count - b.count) * 2 <= longest else { return 0 }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...b.count {
                let substituted = diagonal + (a[i - 1] == b[j - 1] ? 0 : 1)
                diagonal = row[j]
                row[j] = min(substituted, row[j] + 1, row[j - 1] + 1)
            }
        }
        return 1 - Double(row[b.count]) / Double(longest)
    }
}
