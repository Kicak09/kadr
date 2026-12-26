import Foundation

/// When which line of a text moves. A title enters and leaves with the same movement; a caption follows the voice.
struct TextTiming: Sendable {
    private let cue: CaptionCue
    private let speed: Double
    private let natural: Double
    private let exitLength: Double
    private let isReversed: Bool
    private let lineDelay: Double
    private let wait: Double
    /// Time a leader needs before the text appears
    static let leaderLead = 0.35

    init(_ cue: CaptionCue, _ style: CaptionStyle) {
        self.cue = cue
        let duration = max(cue.end - cue.start, 0.01)
        let count = Double(cue.words.count)
        let isTitle = cue.isTitle == true
        let letters = Double(max(1, cue.words.reduce(0) { $0 + $1.text.count }))
        let entrance: Double = switch style.animation {
        case .fadeLift: 0.45 + min(0.045 * count, 0.35)
        case .baselineReveal: 0.7 + min(0.06 * count, 0.45)
        case .trackingCollapse, .behindSpeakerChapter: 0.9
        case .typewriterSoft: letters / max(letters / max(duration * 0.6, 0.2), 22)
        case .popWord: 0.22 + 0.06 * count
        case .activeWordGlow, .activeWordUnderline, .handDrawnUnderline, .markerHighlight, .editorialItalicSwap: 0.45
        }
        wait = isTitle && style.leader != nil ? Self.leaderLead : 0
        let whole = entrance + wait
        natural = whole
        speed = isTitle ? cue.motionLength.map { whole / max(0.1, min($0, duration * 0.45)) } ?? 1 : 1
        exitLength = min(isTitle ? cue.motionLength ?? 0.45 : 0.18, duration * (isTitle ? 0.35 : 0.3))
        // Letters that are typed do not untype themselves.
        isReversed = isTitle && style.animation != .typewriterSoft
        lineDelay = isTitle ? min(style.lineDelay ?? 0, duration * 0.7 / Double(max(1, cue.words.last?.line ?? 0))) : 0
    }

    /// Seconds since a line began to appear. They run backwards while a title leaves.
    func local(line: Int, at time: Double) -> Double { movement(line: line, at: time) - wait }

    /// The same for the leader, which comes first and leaves last.
    func leader(at time: Double) -> Double { movement(line: 0, at: time) }

    private func movement(line: Int, at time: Double) -> Double {
        let entering = (time - cue.start - lineDelay * Double(line)) * speed
        guard isReversed else { return entering }
        return min(entering, (cue.end - time) / exitLength * natural)
    }

    /// Opacity of a text that only fades away
    func fade(at time: Double) -> Double {
        isReversed ? 1 : CubicBezierCurve.easeInOut.value(at: (cue.end - time) / exitLength)
    }

    var writesLineByLine: Bool { lineDelay > 0 }
}

/// Polish typography and places of several texts at once
enum TextRules {
    /// "w", "i", "z" never stay alone at the end of a line.
    static func clings(_ word: String) -> Bool { word.count == 1 && "aiouwzAIOUWZ".contains(word) }

    /// How far a caption moves so that it does not cover a title: above it, or below when there is no room.
    /// - Parameters: rectangles as parts of the picture, y down
    static func evasion(of caption: CGRect, from titles: [CGRect], top: Double, bottom: Double) -> Double {
        let gap = 0.012
        var box = caption
        // Moving away from one title may lead onto the next one.
        for _ in 0..<3 {
            guard let hit = titles.filter({ $0.insetBy(dx: 0, dy: -gap / 2).intersects(box) }).min(by: { $0.minY < $1.minY }) else { break }
            let up = Double(hit.minY) - gap - Double(box.maxY)
            let down = Double(hit.maxY) + gap - Double(box.minY)
            let fitsAbove = Double(box.minY) + up >= top
            let fitsBelow = Double(box.maxY) + down <= bottom
            let isTitleHigher = hit.midY < box.midY - box.height * 0.25
            if fitsBelow, isTitleHigher || !fitsAbove { box.origin.y += CGFloat(down) } else if fitsAbove { box.origin.y += CGFloat(up) } else { break }
        }
        return Double(box.minY - caption.minY)
    }
}
