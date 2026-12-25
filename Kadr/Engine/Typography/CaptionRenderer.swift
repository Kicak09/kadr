import CoreGraphics
import CoreText
import Foundation

/// Rendered text block and its position on the canvas (top left corner, pixels).
struct CaptionBitmap {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var bytesPerRow: Int
    var data: Data
}

/// Draws one phrase at one moment, with all ten animation styles. Owned by a single render queue.
final class CaptionRenderer {
    private struct Word {
        var word: CaptionWord
        var font: CTFont
        var width: CGFloat
        var isDecorated: Bool
        var x: CGFloat = 0
        /// Baseline, y up, relative to the block.
        var baseline: CGFloat = 0
    }

    private struct Layout {
        var words: [Word]
        var lineCount: Int
        var width: CGFloat
        var height: CGFloat
    }

    /// For finding text in the picture; rendering uses its own instance.
    @MainActor static let measuring = CaptionRenderer()

    private let library = FontLibraryManager.shared
    private let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    func render(cue: CaptionCue, style: CaptionStyle, time: Double, canvasWidth: Int, canvasHeight: Int,
                aspect: AspectPreset, motion: MotionSettings) -> CaptionBitmap? {
        guard !cue.words.isEmpty else { return nil }
        let cue = style.cased(cue)
        let canvas = CGSize(width: canvasWidth, height: canvasHeight)
        let fontSize = CGFloat(style.size) * min(canvas.width, canvas.height)
        let maximumWidth = Self.maximumWidth(style, canvas, aspect)
        let local = time - cue.start
        let spring = motion.spring.solver

        // Tracking animates, but line breaks always come from the resting layout.
        var tracking = CGFloat(style.tracking) * fontSize
        if style.animation == .trackingCollapse {
            tracking += fontSize * 0.32 * CGFloat(max(0, 1 - spring.value(at: local * 0.8)))
        }
        let layout = makeLayout(cue: cue, style: style, fontSize: fontSize, tracking: tracking, maximumWidth: maximumWidth)
        guard layout.width > 0 else { return nil }

        let top = Self.top(of: layout, style, canvas, aspect)
        let margin = (fontSize * 0.9).rounded(.up)
        let regionTop = max(0, Int((top - margin).rounded(.down)))
        let regionHeight = min(canvasHeight - regionTop, Int((layout.height + margin * 2).rounded(.up) / 32 + 1) * 32)
        guard regionHeight > 0 else { return nil }

        let bytesPerRow = canvasWidth * 4
        var data = Data(count: bytesPerRow * regionHeight)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let isDrawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: canvasWidth, height: regionHeight, bitsPerComponent: 8,
                                          bytesPerRow: bytesPerRow, space: space, bitmapInfo: info) else { return false }
            // Block origin: bottom left corner of the layout in the y-up bitmap.
            let originY = CGFloat(regionHeight) - (top - CGFloat(regionTop)) - layout.height
            context.translateBy(x: canvas.width / 2, y: originY)
            draw(layout, cue: cue, style: style, time: time, fontSize: fontSize, tracking: tracking, spring: spring, in: context)
            return true
        }
        guard isDrawn else { return nil }
        return CaptionBitmap(x: 0, y: regionTop, width: canvasWidth, height: regionHeight, bytesPerRow: bytesPerRow, data: data)
    }

    /// Resting place of the text block in canvas pixels, y down.
    func bounds(cue: CaptionCue, style: CaptionStyle, canvasWidth: Int, canvasHeight: Int, aspect: AspectPreset) -> CGRect? {
        guard !cue.words.isEmpty else { return nil }
        let cue = style.cased(cue)
        let canvas = CGSize(width: canvasWidth, height: canvasHeight)
        let fontSize = CGFloat(style.size) * min(canvas.width, canvas.height)
        let layout = makeLayout(cue: cue, style: style, fontSize: fontSize, tracking: CGFloat(style.tracking) * fontSize, maximumWidth: Self.maximumWidth(style, canvas, aspect))
        guard layout.width > 0 else { return nil }
        return CGRect(x: (canvas.width - layout.width) / 2, y: Self.top(of: layout, style, canvas, aspect), width: layout.width, height: layout.height)
    }

    private static func maximumWidth(_ style: CaptionStyle, _ canvas: CGSize, _ aspect: AspectPreset) -> CGFloat {
        let insets = aspect.safeInsets
        let safeWidth = canvas.width * CGFloat(1 - 2 * max(insets.leading, insets.trailing))
        return (style.animation == .behindSpeakerChapter ? canvas.width * 0.96 : safeWidth) * CGFloat(style.wrapWidth)
    }

    /// Kept between the safe areas.
    private static func top(of layout: Layout, _ style: CaptionStyle, _ canvas: CGSize, _ aspect: AspectPreset) -> CGFloat {
        let center = canvas.height * CGFloat(style.verticalPosition)
        let isSubtitle = style.verticalPosition > 0.9 && !aspect.isVertical
        let lowest = canvas.height * CGFloat(1 - (isSubtitle ? 0.04 : aspect.safeInsets.bottom))
        return min(max(center - layout.height / 2, canvas.height * 0.03), lowest - layout.height)
    }

    // MARK: Layout

    private func makeLayout(cue: CaptionCue, style: CaptionStyle, fontSize: CGFloat, tracking: CGFloat, maximumWidth: CGFloat) -> Layout {
        let regular = library.font(style.fontID, weight: style.weight, italic: style.italic, size: fontSize)
        // Serif letters are smaller at the same size: a small optical correction.
        let accent = library.font(style.accentFontID, weight: min(style.weight, 500), italic: true, size: fontSize * 1.08)
        let hasKeyword = cue.words.contains(where: \.isEmphasized)
        // The italic swap changes widths, so it stays on chosen words; without one the longest word is used.
        let longest = cue.words.max { $0.text.count < $1.text.count }?.id
        let natural = CGFloat(style.tracking) * fontSize

        var words = cue.words.map { word -> Word in
            let isSwapped = style.animation == .editorialItalicSwap && (hasKeyword ? word.isEmphasized : word.id == longest)
            let isDecorated = isSwapped || (style.animation.decoratesWord && (style.emphasis == .activeWord || word.isEmphasized))
            let font = isSwapped ? accent : regular
            return Word(word: word, font: font, width: measure(word.text, font, natural), isDecorated: isDecorated)
        }
        // A single word cannot be wrapped, so a too long one makes the text smaller.
        if let widest = words.map(\.width).max(), widest > maximumWidth * 1.001, maximumWidth > 0 {
            let factor = maximumWidth / widest * 0.995
            return makeLayout(cue: cue, style: style, fontSize: fontSize * factor, tracking: tracking * factor, maximumWidth: maximumWidth)
        }
        let spaceWidth = measure(" ", regular, natural)

        // Greedy wrap, then a narrower limit as long as the line count stays: gives balanced lines.
        func breaks(_ limit: CGFloat) -> [Range<Int>] {
            var lines: [Range<Int>] = []
            var start = 0
            var width: CGFloat = 0
            for index in words.indices {
                let added = words[index].width + (index > start ? spaceWidth : 0)
                if index > start, width + added > limit {
                    lines.append(start..<index)
                    start = index
                    width = words[index].width
                } else {
                    width += added
                }
            }
            lines.append(start..<words.count)
            return lines
        }
        var lines = breaks(maximumWidth)
        if lines.count > 1 {
            var low = maximumWidth * 0.4
            var high = maximumWidth
            for _ in 0..<8 {
                let middle = (low + high) / 2
                if breaks(middle).count == lines.count { high = middle } else { low = middle }
            }
            lines = breaks(high)
        }

        let ascent = CTFontGetAscent(regular)
        let descent = CTFontGetDescent(regular)
        let lineHeight = (ascent + descent) * CGFloat(style.lineSpacing)
        let height = lineHeight * CGFloat(lines.count - 1) + ascent + descent
        let animatedSpace = measure(" ", regular, tracking)
        var blockWidth: CGFloat = 0
        for (lineIndex, line) in lines.enumerated() {
            for index in line where tracking != natural { words[index].width = measure(words[index].word.text, words[index].font, tracking) }
            let width = line.reduce(CGFloat(0)) { $0 + words[$1].width } + animatedSpace * CGFloat(line.count - 1)
            blockWidth = max(blockWidth, width)
            var x = -width / 2
            for index in line {
                words[index].x = x
                words[index].baseline = height - ascent - lineHeight * CGFloat(lineIndex)
                x += words[index].width + animatedSpace
            }
        }
        return Layout(words: words, lineCount: lines.count, width: blockWidth, height: height)
    }

    private func attributes(_ font: CTFont, _ tracking: CGFloat, _ color: CGColor) -> [NSAttributedString.Key: Any] {
        [NSAttributedString.Key(kCTFontAttributeName as String): font,
         NSAttributedString.Key(kCTKernAttributeName as String): tracking,
         NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
    }

    private func measure(_ text: String, _ font: CTFont, _ tracking: CGFloat) -> CGFloat {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes(font, tracking, CGColor(gray: 1, alpha: 1))))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    // MARK: Drawing

    private func cgColor(_ color: RGBAColor, _ alpha: Double = 1) -> CGColor {
        CGColor(colorSpace: space, components: [color.red, color.green, color.blue, color.alpha * alpha]) ?? CGColor(gray: 1, alpha: 1)
    }

    private func draw(_ layout: Layout, cue: CaptionCue, style: CaptionStyle, time: Double, fontSize: CGFloat,
                      tracking: CGFloat, spring: SpringSolver, in context: CGContext) {
        let local = time - cue.start
        let duration = cue.end - cue.start
        // Every phrase leaves softly; short ones faster.
        let exit = CubicBezierCurve.easeInOut.value(at: (cue.end - time) / min(0.18, duration * 0.3))
        let count = layout.words.count
        let characters = max(1, cue.words.reduce(0) { $0 + $1.text.count })

        drawBoxes(layout, style: style, alpha: entrance(local) * exit, fontSize: fontSize, in: context)

        // Marker strokes lie under all letters, including those of neighbouring words.
        if style.animation == .markerHighlight {
            for word in layout.words where word.isDecorated {
                let grow = CubicBezierCurve.cinematic.value(at: (time - word.word.start + 0.05) / 0.38)
                let fade = style.emphasis == .activeWord ? CubicBezierCurve.easeInOut.value(at: (word.word.end + 0.35 - time) / 0.25) : 1
                EmphasisDecorator.marker(in: context, word: rect(word, fontSize), baseline: word.baseline, fontSize: fontSize,
                                         progress: grow, color: cgColor(style.accentColor, 0.82 * fade * exit), seed: seed(word))
            }
        }

        var written = 0
        for (index, word) in layout.words.enumerated() {
            var alpha = exit
            var offset = CGPoint.zero
            var scale: CGFloat = 1
            var color = style.textColor
            var clip: CGRect?
            var glow: Double = 0
            let activity = self.activity(of: word.word, at: time)

            switch style.animation {
            case .fadeLift:
                let start = local - Double(index) * min(0.045, 0.35 / Double(count))
                alpha *= CubicBezierCurve.easeOut.value(at: start / 0.40)
                offset.y = -fontSize * 0.28 * CGFloat(1 - spring.value(at: start))
            case .baselineReveal:
                let start = local - Double(index) * min(0.06, 0.45 / Double(count))
                let rise = CubicBezierCurve.easeOut.value(at: start / 0.7)
                offset.y = -fontSize * 1.15 * CGFloat(1 - rise)
                // Letters come out of an invisible line just below the baseline.
                clip = CGRect(x: word.x - fontSize * 0.3, y: word.baseline - fontSize * 0.32, width: word.width + fontSize * 0.6, height: fontSize * 1.5)
            case .trackingCollapse:
                alpha *= CubicBezierCurve.easeInOut.value(at: local / 0.55)
            case .typewriterSoft:
                // The whole phrase is written within 60 % of its time, at most at 22 characters per second.
                let pace = max(Double(characters) / max(duration * 0.6, 0.2), 22)
                drawTyped(word, visible: local * pace - Double(written), style: style, tracking: tracking, alpha: alpha, fontSize: fontSize, in: context)
                written += word.word.text.count
                continue
            case .activeWordGlow:
                alpha *= entrance(local)
                let amount = word.isDecorated ? (style.emphasis == .activeWord ? activity : reached(word.word, time)) : 0
                color = style.textColor.mixed(with: style.accentColor, amount)
                alpha *= 0.74 + 0.26 * amount
                scale = 1 + 0.06 * CGFloat(amount)
                glow = amount
            case .activeWordUnderline, .handDrawnUnderline, .markerHighlight, .editorialItalicSwap:
                alpha *= entrance(local)
                if style.animation == .editorialItalicSwap, word.isDecorated { color = style.accentColor }
                if style.animation == .markerHighlight, word.isDecorated {
                    // Dark ink on a light marker.
                    let covered = CubicBezierCurve.cinematic.value(at: (time - word.word.start + 0.05) / 0.38)
                        * (style.emphasis == .activeWord ? CubicBezierCurve.easeInOut.value(at: (word.word.end + 0.35 - time) / 0.25) : 1)
                    color = style.textColor.mixed(with: RGBAColor(hex: 0x1A1712), covered)
                }
            case .popWord:
                // Titles have no spoken times: their words follow each other quickly.
                let isTitle = word.word.start <= cue.start + 0.001 && word.word.end >= cue.end - 0.001
                let lead: Double = isTitle ? -0.06 * Double(index) : 0.03
                let step: Double = (time - word.word.start + lead) / 0.2
                guard step > 0 else { continue }
                let back: Double = min(step, 1) - 1
                let square: Double = back * back
                // Grows a little beyond its size and settles.
                let growth: Double = 1 + square * (2.9 * back + 1.9)
                scale = CGFloat(0.55 + 0.45 * growth)
                alpha *= min(1, step * 3)
                // A title keeps its own colour.
                let amount = word.isDecorated && !isTitle ? (style.emphasis == .activeWord ? activity : 1) : 0
                color = style.textColor.mixed(with: style.accentColor, amount)
            case .behindSpeakerChapter:
                alpha *= CubicBezierCurve.easeInOut.value(at: local / 0.9) * 0.94
                scale = 0.97 + 0.03 * CGFloat(spring.value(at: local * 0.6))
            }

            drawWord(word, style: style, tracking: tracking, color: color, alpha: alpha, offset: offset, scale: scale, clip: clip,
                     glow: glow, fontSize: fontSize, in: context)

            guard word.isDecorated else { continue }
            let grow = CubicBezierCurve.cinematic.value(at: (time - word.word.start) / max(0.22, min(0.45, word.word.end - word.word.start)))
            let fade = style.emphasis == .activeWord ? CubicBezierCurve.easeInOut.value(at: (word.word.end + 0.30 - time) / 0.25) : 1
            let ink = cgColor(style.accentColor, fade * exit)
            if style.animation == .activeWordUnderline {
                EmphasisDecorator.underline(in: context, word: rect(word, fontSize), baseline: word.baseline, fontSize: fontSize, progress: grow, color: ink)
            } else if style.animation == .handDrawnUnderline {
                EmphasisDecorator.handDrawnUnderline(in: context, word: rect(word, fontSize), baseline: word.baseline, fontSize: fontSize,
                                                     progress: grow, color: ink, seed: seed(word))
            }
        }
    }

    /// One label per line, like strips of tape.
    private func drawBoxes(_ layout: Layout, style: CaptionStyle, alpha: Double, fontSize: CGFloat, in context: CGContext) {
        guard let color = style.boxColor, alpha > 0.002 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setFillColor(cgColor(color, alpha))
        for (baseline, words) in Dictionary(grouping: layout.words, by: \.baseline).sorted(by: { $0.key > $1.key }) {
            let left = words.map(\.x).min() ?? 0
            let right = words.map { $0.x + $0.width }.max() ?? 0
            let box = CGRect(x: left - fontSize * 0.24, y: baseline - fontSize * 0.27, width: right - left + fontSize * 0.48, height: fontSize * 1.18)
            context.addPath(CGPath(roundedRect: box, cornerWidth: fontSize * 0.07, cornerHeight: fontSize * 0.07, transform: nil))
            context.fillPath()
        }
    }

    /// The contour goes below the letters, so it never makes them thinner.
    private func drawContour(_ text: NSAttributedString, at point: CGPoint, style: CaptionStyle, alpha: Double = 1, in context: CGContext) {
        guard let width = style.outline, width > 0.001 else { return }
        let brightness = style.textColor.red * 0.3 + style.textColor.green * 0.6 + style.textColor.blue * 0.1
        let contour = NSMutableAttributedString(attributedString: text)
        let all = NSRange(location: 0, length: contour.length)
        contour.addAttribute(NSAttributedString.Key(kCTStrokeWidthAttributeName as String), value: width * 200, range: all)
        contour.addAttribute(NSAttributedString.Key(kCTStrokeColorAttributeName as String), value: CGColor(gray: brightness > 0.45 ? 0.04 : 1, alpha: CGFloat(alpha)), range: all)
        context.saveGState()
        context.setLineJoin(.round)
        context.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(contour), context)
        context.restoreGState()
    }

    private func rect(_ word: Word, _ fontSize: CGFloat) -> CGRect {
        CGRect(x: word.x, y: word.baseline - fontSize * 0.25, width: word.width, height: fontSize)
    }

    private func seed(_ word: Word) -> UInt64 {
        // UUID.hashValue changes with every launch; the bytes do not.
        let bytes = word.word.id.uuid
        return UInt64(bytes.0) << 24 | UInt64(bytes.1) << 16 | UInt64(bytes.2) << 8 | UInt64(bytes.3)
    }

    private func entrance(_ local: Double) -> Double { CubicBezierCurve.easeOut.value(at: local / 0.25) }

    private func reached(_ word: CaptionWord, _ time: Double) -> Double {
        CubicBezierCurve.easeInOut.value(at: (time - word.start) / 0.2)
    }

    /// 0...1, soft window around the time in which the word is spoken.
    private func activity(of word: CaptionWord, at time: Double) -> Double {
        let ramp = 0.12
        return min(CubicBezierCurve.easeInOut.value(at: (time - word.start + ramp * 0.6) / ramp),
                   CubicBezierCurve.easeInOut.value(at: (word.end + ramp - time) / ramp))
    }

    private func drawWord(_ word: Word, style: CaptionStyle, tracking: CGFloat, color: RGBAColor, alpha: Double, offset: CGPoint,
                          scale: CGFloat, clip: CGRect?, glow: Double, fontSize: CGFloat, in context: CGContext) {
        guard alpha > 0.002 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        if let clip { context.clip(to: clip) }
        context.setAlpha(CGFloat(min(alpha, 1)))
        let center = CGPoint(x: word.x + word.width / 2, y: word.baseline + fontSize * 0.33)
        context.translateBy(x: center.x + offset.x, y: center.y + offset.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -center.x, y: -center.y)
        // Low opacity blur instead of an outline.
        if glow > 0.05 {
            context.setShadow(offset: .zero, blur: fontSize * 0.30, color: cgColor(style.accentColor, 0.45 * glow))
        } else {
            context.setShadow(offset: CGSize(width: 0, height: -fontSize * 0.03), blur: fontSize * 0.22, color: CGColor(gray: 0, alpha: CGFloat(style.shadowOpacity)))
        }
        let text = NSAttributedString(string: word.word.text, attributes: attributes(word.font, tracking, cgColor(color)))
        drawContour(text, at: CGPoint(x: word.x, y: word.baseline), style: style, in: context)
        let line = CTLineCreateWithAttributedString(text)
        context.textPosition = CGPoint(x: word.x, y: word.baseline)
        CTLineDraw(line, context)
    }

    private func drawTyped(_ word: Word, visible: Double, style: CaptionStyle, tracking: CGFloat, alpha: Double, fontSize: CGFloat, in context: CGContext) {
        guard visible > 0, alpha > 0.002 else { return }
        let text = NSMutableAttributedString(string: "")
        var written = 0
        for (index, character) in word.word.text.enumerated() {
            // Hidden letters are transparent, not absent, so nothing moves while typing.
            let shown = min(max((visible - Double(index)) / 1.6, 0), 1)
            if shown > 0.5 { written = index + 1 }
            text.append(NSAttributedString(string: String(character), attributes: attributes(word.font, tracking, cgColor(style.textColor, shown))))
        }
        context.saveGState()
        defer { context.restoreGState() }
        context.setAlpha(CGFloat(alpha))
        context.setShadow(offset: CGSize(width: 0, height: -fontSize * 0.03), blur: fontSize * 0.22, color: CGColor(gray: 0, alpha: CGFloat(style.shadowOpacity)))
        drawContour(text.attributedSubstring(from: NSRange(location: 0, length: String(word.word.text.prefix(written)).utf16.count)), at: CGPoint(x: word.x, y: word.baseline), style: style, in: context)
        context.textPosition = CGPoint(x: word.x, y: word.baseline)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
    }
}
