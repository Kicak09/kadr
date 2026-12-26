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
    var isUppercase: Bool?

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
}

/// One phrase shown at a time.
struct CaptionCue: Codable, Sendable, Equatable, Identifiable {
    var id: UUID
    var words: [CaptionWord]
    var start: Double
    var end: Double
    /// Its words have no spoken times.
    var isTitle: Bool?

    var text: String { words.map(\.text).joined(separator: " ") }
}

/// Free text that is not tied to the transcript: chapters, dates, quotes.
extension CaptionCue {
    /// The same text while its numbers run up from zero: "120 mm" goes 0, 7, 31 … 120.
    func counting(_ progress: Double) -> CaptionCue {
        let part = CubicBezierCurve.easeOut.value(at: min(max(progress, 0), 1))
        guard part < 1 else { return self }
        var cue = self
        for index in cue.words.indices {
            let text = cue.words[index].text
            guard let range = text.range(of: #"\d+([.,]\d+)?"#, options: .regularExpression) else { continue }
            let number = String(text[range])
            let decimals = number.firstIndex(where: { $0 == "." || $0 == "," }).map { number.distance(from: $0, to: number.endIndex) - 1 } ?? 0
            guard let value = Double(number.replacingOccurrences(of: ",", with: ".")) else { continue }
            var shown = String(format: "%.\(decimals)f", decimals == 0 ? (value * part).rounded(.down) : value * part)
            if number.contains(",") { shown = shown.replacingOccurrences(of: ".", with: ",") }
            cue.words[index].text = text.replacingCharacters(in: range, with: shown)
        }
        return cue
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
    /// Number of its place in that template
    var templatePlace: Int?

    /// A title behaves like a cue whose words appear at once.
    var cue: CaptionCue {
        let words = text.split(whereSeparator: \.isWhitespace).enumerated().map { index, word in
            CaptionWord(id: Self.wordID(id, index), text: String(word), start: start,
                        end: start + duration, isEmphasized: false)
        }
        return CaptionCue(id: id, words: words, start: start, end: start + duration, isTitle: true)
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
