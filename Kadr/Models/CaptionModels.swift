import Foundation

/// Colour stored as sRGB components, independent of UIKit.
struct RGBAColor: Codable, Sendable, Equatable, Hashable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, alpha: alpha)
    }

    static let white = RGBAColor(hex: 0xF7F7F5)
    static let cream = RGBAColor(hex: 0xF5EBD9)
    static let sage = RGBAColor(hex: 0x34D399)
    static let amber = RGBAColor(hex: 0xE9B872)
    static let butter = RGBAColor(hex: 0xF6DC8B)

    func mixed(with other: RGBAColor, _ t: Double) -> RGBAColor {
        RGBAColor(red: red + (other.red - red) * t, green: green + (other.green - green) * t,
                  blue: blue + (other.blue - blue) * t, alpha: alpha + (other.alpha - alpha) * t)
    }
}

enum CaptionAnimationStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case fadeLift, baselineReveal, trackingCollapse, typewriterSoft, activeWordGlow
    case activeWordUnderline, handDrawnUnderline, markerHighlight, editorialItalicSwap
    /// Words jump in one by one, exactly when they are spoken
    case popWord
    /// Uncovered from left to right as if a hand wrote it now
    case handwriting
    case behindSpeakerChapter

    var id: String { rawValue }

    /// Styles that decorate one word. They follow the spoken word, or stay on the emphasised ones.
    var decoratesWord: Bool {
        switch self {
        case .activeWordGlow, .activeWordUnderline, .handDrawnUnderline, .markerHighlight,
             .editorialItalicSwap, .popWord: true
        default: false
        }
    }
}

/// Which words a decorating style applies to.
enum CaptionEmphasisMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case activeWord, keywords
    var id: String { rawValue }
}

enum TextSide: String, Codable, CaseIterable, Sendable { case leading, trailing }

/// Look of everything below the first line: the role under a name, the source under a quote.
struct SecondLineStyle: Codable, Sendable, Equatable {
    var fontID: String
    var weight: Double = 500
    /// Part of the size of the first line
    var scale: Double = 0.6
    var textColor: RGBAColor = .white
    var boxColor: RGBAColor?
}

/// Thin line from the text to a point in the picture. The point is a part of the frame, so it stays on its object when the text changes.
struct CalloutLeader: Codable, Sendable, Equatable {
    var x: Double = 0.36
    var y: Double = 0.62

    /// In a narrow film the line to the point would fall straight down.
    mutating func fit(_ aspect: AspectPreset) {
        let (wide, narrow) = (0.36, 0.2)
        if aspect.isVertical, abs(x - wide) < 0.01 { x = narrow } else if !aspect.isVertical, abs(x - narrow) < 0.01 { x = wide }
    }
}

/// What stands before the points of a list
enum ListMark: String, Codable, CaseIterable, Sendable { case dot, number }

struct CaptionStyle: Codable, Sendable, Equatable {
    var fontID: String = "Inter"
    var accentFontID: String = "EB Garamond"
    var weight: Double = 600
    var italic = false
    var animation: CaptionAnimationStyle = .fadeLift
    var emphasis: CaptionEmphasisMode = .activeWord
    /// Font size as a fraction of the shorter canvas edge.
    var size: Double = 0.058
    /// Letter spacing in em.
    var tracking: Double = -0.01
    /// Line height multiplier.
    var lineSpacing: Double = 1.12
    /// Usable width as a fraction of the safe width.
    var wrapWidth: Double = 0.92
    /// Vertical centre of the text block, 0 = top, 1 = bottom.
    var verticalPosition: Double = 0.70
    var textColor: RGBAColor = .white
    var accentColor: RGBAColor = .sage
    var shadowOpacity: Double = 0.35
    var maxWordsPerCue: Int = 6
    /// Label behind every line; `nil` = none
    var boxColor: RGBAColor?
    /// Dark (or light, for dark letters) contour in em; `nil` = none
    var outline: Double?
    /// Soft dark (or light) patch behind the letters. `nil` = the app decides, 0 = never
    var backing: Double?
    /// What the app chooses by itself
    static let automaticBacking = 0.6
    var isUppercase: Bool?
    /// Edge at which the text stands; `nil` = in the middle
    var side: TextSide?
    var secondLine: SecondLineStyle?
    /// Seconds between the lines of a list that builds up
    var lineDelay: Double?
    var leader: CalloutLeader?
    var listMark: ListMark?

    var hasLabel: Bool { boxColor != nil || secondLine?.boxColor != nil }
    /// Labels of one colour are drawn as one plate around both lines.
    var sharesLabel: Bool { boxColor != nil && boxColor == secondLine?.boxColor }

    /// The point that stays where it is while the text grows or turns: the edge at which it stands, or its middle.
    func pivot(in aspect: AspectPreset) -> (x: Double, y: Double) {
        let insets = aspect.safeInsets
        return switch side {
        case .leading: (insets.leading, verticalPosition)
        case .trailing: (1 - insets.trailing, verticalPosition)
        case nil: (0.5, verticalPosition)
        }
    }

    /// The words as they are drawn.
    func cased(_ cue: CaptionCue) -> CaptionCue {
        guard isUppercase == true else { return cue }
        var cue = cue
        for index in cue.words.indices { cue.words[index].text = cue.words[index].text.uppercased(with: Locale(identifier: "pl_PL")) }
        return cue
    }
}

/// One word placed on the timeline (seconds).
struct CaptionWord: Codable, Sendable, Equatable, Identifiable {
    var id: UUID
    var text: String
    var start: Double
    var end: Double
    var isEmphasized: Bool
    /// Number of its line, where the author pressed Return
    var line: Int?
    /// The text whose room it takes: a running number does not push its neighbours
    var room: String?
}

/// One phrase shown at a time.
struct CaptionCue: Codable, Sendable, Equatable, Identifiable {
    var id: UUID
    var words: [CaptionWord]
    var start: Double
    var end: Double
    /// Its words have no spoken times.
    var isTitle: Bool?
    /// Seconds of the entrance and of the exit, chosen by hand
    var motionLength: Double?

    var text: String { words.map(\.text).joined(separator: " ") }
}

/// Free text that is not tied to the transcript: chapters, dates, quotes.
extension CaptionCue {
    /// The same text while its numbers run up from zero: "120 mm" goes 0, 7, 31 … 120.
    func counting(_ progress: Double) -> CaptionCue {
        let part = CubicBezierCurve.easeOut.value(at: min(max(progress, 0), 1))
        var cue = self
        guard part < 1 else {
            // At the end the digits stay where the running ones stood.
            for index in cue.words.indices where cue.words[index].text.contains(where: \.isNumber) { cue.words[index].room = cue.words[index].text }
            return cue
        }
        var index = 0
        while index < cue.words.count {
            defer { index += 1 }
            let text = cue.words[index].text
            if let groups = thousands(from: index) {
                // "10 000" is one number, also when its parts are two words.
                let digits = groups.map { String(cue.words[$0.word].text[$0.range]).filter(\.isNumber) }
                // "1 850,5": what stands behind the comma runs along.
                let end = groups[groups.count - 1]
                let tail = cue.words[end.word].text[end.range.upperBound...].range(of: #"^[.,]\d+"#, options: .regularExpression)
                let comma = tail.map { String(cue.words[end.word].text[$0]) } ?? ""
                guard let value = Double(digits.joined() + comma.replacingOccurrences(of: ",", with: ".")) else { continue }
                let now = comma.isEmpty ? (value * part).rounded(.down) : value * part
                let written = String(format: "%.\(max(0, comma.count - 1))f", now).split(separator: ".").map(String.init)
                if let tail, written.count > 1 { cue.words[end.word].text.replaceSubrange(tail, with: comma.prefix(1) + written[1]) }
                var left = written[0]
                for (group, whole) in zip(groups, digits).reversed() {
                    let isFirst = group.word == groups[0].word
                    let shown = isFirst ? left : String(left.suffix(whole.count))
                    left = isFirst ? "" : String(left.dropLast(whole.count))
                    let old = cue.words[group.word].text
                    cue.words[group.word].text = old.replacingCharacters(in: group.range, with: isFirst ? Self.spaced(shown, like: String(old[group.range])) : shown)
                    cue.words[group.word].room = words[group.word].text
                }
                index = groups[groups.count - 1].word
                continue
            }
            guard let range = Self.amount(in: text) else { continue }
            let number = String(text[range])
            let decimals = number.firstIndex(where: { $0 == "." || $0 == "," }).map { number.distance(from: $0, to: number.endIndex) - 1 } ?? 0
            guard let value = Double(number.replacingOccurrences(of: ",", with: ".")) else { continue }
            var shown = String(format: "%.\(decimals)f", decimals == 0 ? (value * part).rounded(.down) : value * part)
            if number.contains(",") { shown = shown.replacingOccurrences(of: ".", with: ",") }
            cue.words[index].text = text.replacingCharacters(in: range, with: shown)
            cue.words[index].room = text
        }
        return cue
    }

    /// Whether there is a number in it that can run up
    var canCount: Bool { counting(0) != self }

    /// The number of a word if it is an amount. "3/4", "5:40", "10–12", "01" and "A4" are not: half of them would say something else.
    private static func amount(in text: String) -> Range<String.Index>? {
        guard let range = text.range(of: #"\d+([.,]\d+)?"#, options: .regularExpression), text[range.upperBound...].allSatisfy({ !$0.isASCII || !$0.isNumber }) else { return nil }
        if range.lowerBound > text.startIndex, text[text.index(before: range.lowerBound)].isLetter { return nil }
        let number = text[range]
        return number.count > 1 && number.first == "0" && number.allSatisfy(\.isNumber) ? nil : range
    }

    /// A card whose first line is an amount of two digits or more: "73%", but neither "1" on a badge nor "01"
    static func isLargeNumber(_ text: String) -> Bool {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        guard line.filter({ $0.isASCII && $0.isNumber }).count > 1, let first = line.first, first.isNumber || "+-−~<>".contains(first) else { return false }
        return line.split(whereSeparator: \.isWhitespace).first.map { amount(in: String($0)) != nil } ?? false
    }

    /// The parts of a number written in groups of three digits, beginning in this word
    private func thousands(from index: Int) -> [(word: Int, range: Range<String.Index>)]? {
        let text = words[index].text
        guard let first = text.range(of: "(?<![\\d.,])\\d{1,3}([\u{A0}\u{202F}]\\d{3})*(?![\\d.,])", options: .regularExpression) else { return nil }
        var groups = [(word: index, range: first)]
        if first.upperBound == text.endIndex {
            for next in words.indices.dropFirst(index + 1) {
                let other = words[next].text
                guard words[next].line == words[index].line, let range = other.range(of: #"^\d{3}(?!\d)"#, options: .regularExpression) else { break }
                groups.append((next, range))
                if range.upperBound != other.endIndex { break }
            }
        }
        return groups.count > 1 || text[first].contains(where: \.isWhitespace) ? groups : nil
    }

    private static func spaced(_ digits: String, like pattern: String) -> String {
        guard let space = pattern.first(where: \.isWhitespace) else { return digits }
        var result = ""
        for (index, digit) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 { result.append(space) }
            result.append(digit)
        }
        return result
    }
}

struct TitleClip: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var text: String
    var start: Double
    var duration: Double = 3
    var style: CaptionStyle
    var transform = TransformTrack()
    /// Movement while the text stands
    var loop: ElementLoop?
    /// The number in the text runs up from zero.
    var countsUp: Bool?
    /// Begins a chapter in the description on YouTube
    var isChapter: Bool?
    /// Placed by a film template; the next one replaces it.
    var isFromTemplate: Bool?
    /// Seconds of the entrance and of the exit; `nil` = as designed
    var motionLength: Double?
    /// Number of its place in that template
    var templatePlace: Int?
    /// The drawing on which it is written
    var plate: TextPlate?
    /// The insert whose source it names
    var signs: UUID?

    /// A title behaves like a cue whose words appear at once.
    var cue: CaptionCue {
        // Return begins a line, a hard space keeps two words together.
        let lines = text.split(whereSeparator: \.isNewline).map { $0.split { $0.isWhitespace && $0 != "\u{A0}" && $0 != "\u{202F}" } }.filter { !$0.isEmpty }
        var words: [CaptionWord] = []
        for (line, parts) in lines.enumerated() {
            for part in parts { words.append(CaptionWord(id: Self.wordID(id, words.count), text: String(part), start: start, end: start + duration, isEmphasized: false, line: line)) }
        }
        return CaptionCue(id: id, words: words, start: start, end: start + duration, isTitle: true, motionLength: motionLength)
    }

    private static func wordID(_ base: UUID, _ index: Int) -> UUID {
        var bytes = base.uuid
        bytes.15 ^= UInt8(truncatingIfNeeded: index &+ 1)
        bytes.14 ^= UInt8(truncatingIfNeeded: (index &+ 1) >> 8)
        return UUID(uuid: bytes)
    }
}

/// Groups transcript words into readable phrases.
enum CaptionBuilder {
    static func cues(from words: [CaptionWord], maxWords: Int, maxCharacters: Int = 42,
                     maxGap: Double = 0.6) -> [CaptionCue] {
        var cues: [CaptionCue] = []
        var current: [CaptionWord] = []

        func flush() {
            guard let first = current.first, let last = current.last else { return }
            cues.append(CaptionCue(id: first.id, words: current, start: first.start, end: last.end))
            current = []
        }

        for word in words.sorted(by: { $0.start < $1.start }) {
            if let last = current.last {
                let length = current.reduce(0) { $0 + $1.text.count + 1 } + word.text.count
                let sentenceEnds = last.text.last.map { ".?!…".contains($0) } ?? false
                let clauseEnds = (last.text.last.map { ",;:–—".contains($0) } ?? false) && current.count >= 3
                if current.count >= max(1, maxWords) || length > maxCharacters
                    || word.start - last.end > maxGap || sentenceEnds || clauseEnds {
                    flush()
                }
            }
            current.append(word)
        }
        flush()

        // Hold every phrase a moment after the last word, but never over the next one.
        for index in cues.indices {
            let limit = index + 1 < cues.count ? cues[index + 1].start : .infinity
            cues[index].end = max(cues[index].start + 0.05, min(cues[index].end + 0.35, limit))
        }
        return cues
    }
}

enum FontCategory: String, CaseIterable, Sendable, Identifiable {
    case serif, sans, handwritten, mono, user
    var id: String { rawValue }
}
