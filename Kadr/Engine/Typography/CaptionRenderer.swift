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

/// What is visible of a text at one moment. Two equal ones are the same picture, so nothing has to be drawn again.
///
/// Drawing takes everything from here, with the rounding: the preview and the export get the same letters, whatever was drawn before.
struct TextScene: Equatable {
    fileprivate enum Step: Equatable {
        case leader(to: CGPoint, dot: Double, first: Double, second: Double, alpha: Double)
        /// - Parameter line: any word of the line
        case box(line: Int, alpha: Double)
        /// One label around all lines, with a bar at its edge
        case plate(alpha: Double)
        case marker(word: Int, progress: Double, alpha: Double)
        case word(Int, color: RGBAColor, alpha: Double, y: CGFloat, scale: CGFloat, rises: Bool, glow: Double)
        case typed(word: Int, visible: Double, alpha: Double)
        case written(word: Int, progress: Double, alpha: Double)
        case underline(word: Int, progress: Double, alpha: Double)
        case stroke(word: Int, progress: Double, alpha: Double)
    }

    fileprivate let setting: CaptionRenderer.Setting
    fileprivate var steps: [Step] = []
    /// Part of the canvas that is drawn
    fileprivate(set) var x = 0, y = 0, width = 0, height = 0
    /// Lower middle of the lines on the canvas
    fileprivate var middle: CGFloat = 0, bottom: CGFloat = 0

    static func == (a: TextScene, b: TextScene) -> Bool {
        a.setting === b.setting && a.x == b.x && a.y == b.y && a.width == b.width && a.height == b.height && a.middle == b.middle && a.bottom == b.bottom && a.steps == b.steps
    }
}

/// Draws one phrase at one moment, with all ten animation styles. Owned by a single render queue.
final class CaptionRenderer {
    fileprivate struct Word {
        var word: CaptionWord
        var font: CTFont
        var width: CGFloat
        var isDecorated: Bool
        var size: CGFloat
        var line: Int
        var isSecond: Bool
        /// Number or dot before a point of a list
        var isMark = false
        var x: CGFloat = 0
        /// Baseline, y up, relative to the block.
        var baseline: CGFloat = 0
    }

    /// The lines of a text. Finding them is slow, so they are kept while the text and its style stay the same.
    fileprivate final class Setting {
        struct Key: Equatable {
            var cue: CaptionCue
            var style: CaptionStyle
            var fontSize: CGFloat
            var tracking: CGFloat
            var maximumWidth: CGFloat
            /// Only spread letters have to respect it.
            var widest: CGFloat
            var fonts: Int
        }

        let key: Key
        /// With the letters as they are written
        let cue: CaptionCue
        let layout: Layout
        var style: CaptionStyle { key.style }
        var fontSize: CGFloat { key.fontSize }

        init(_ key: Key, _ cue: CaptionCue, _ layout: Layout) { (self.key, self.cue, self.layout) = (key, cue, layout) }
    }

    fileprivate struct Layout {
        var words: [Word]
        var lineCount: Int
        var width: CGFloat
        var height: CGFloat
        var tracking: CGFloat
        /// From the top to the middle of the letters
        var middle: CGFloat
    }

    /// For finding text in the picture; rendering uses its own instance.
    @MainActor static let measuring = CaptionRenderer()

    private let library = FontLibraryManager.shared
    /// The ones used last stand at the end.
    private var settings: [Setting] = []
    private let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// Only the letters: the soft patch behind them belongs to the film.
    func render(cue: CaptionCue, style: CaptionStyle, time: Double, canvasWidth: Int, canvasHeight: Int,
                aspect: AspectPreset, motion: MotionSettings, enlargement: Double = 1, leaderPoint: CGPoint? = nil) -> CaptionBitmap? {
        scene(cue: cue, style: style, time: time, canvas: CGSize(width: canvasWidth, height: canvasHeight), aspect: aspect, motion: motion, enlargement: enlargement, leaderPoint: leaderPoint).flatMap(draw)
    }

    /// - Returns: `nil` when nothing of the text is seen
    func scene(cue: CaptionCue, style: CaptionStyle, time: Double, canvas: CGSize, aspect: AspectPreset, motion: MotionSettings,
               enlargement: Double = 1, leaderPoint: CGPoint? = nil) -> TextScene? {
        guard !cue.words.isEmpty else { return nil }
        let timing = TextTiming(style.cased(cue), style)
        let spring = motion.spring.solver
        let fontSize = CGFloat(style.size) * min(canvas.width, canvas.height)

        // Tracking animates, but line breaks always come from the resting layout.
        var extra: CGFloat = 0
        if style.animation == .trackingCollapse {
            extra = Self.rounded(fontSize * 0.32 * CGFloat(max(0, 1 - spring.value(at: timing.local(line: 0, at: time) * 0.8))), 64)
        }
        let setting = setting(cue, style, canvas, aspect, extra: extra, widest: canvas.width * 0.94 / CGFloat(max(1, enlargement)))
        let layout = setting.layout
        guard layout.width > 0 else { return nil }

        let top = Self.top(of: layout, style, canvas, aspect)
        let middle = Self.middle(of: layout, style, canvas, aspect)
        var scene = TextScene(setting: setting, middle: middle, bottom: top + layout.height)
        // The point of a leader may lie far below or above the text.
        let point = style.leader.map { leader in leaderPoint ?? CGPoint(x: leader.x, y: leader.y) }
        if let point {
            let end = CGPoint(x: Self.rounded(point.x * canvas.width - middle, 16), y: Self.rounded(scene.bottom - point.y * canvas.height, 16))
            leader(to: end, local: timing.leader(at: time), alpha: timing.fade(at: time)).map { scene.steps.append($0) }
        }
        scene.steps += steps(of: setting, at: time, timing: timing, spring: spring)
        guard !scene.steps.isEmpty else { return nil }

        let margin = (fontSize * 0.9).rounded(.up)
        let depth = point.map { min(max($0.y, -0.2), 1.2) * canvas.height - top } ?? 0
        let upper = min(0, depth) - margin
        let lower = max(layout.height, depth) + margin
        scene.y = max(0, Int((top + upper).rounded(.down)))
        scene.height = min(Int(canvas.height) - scene.y, Int((lower - upper).rounded(.up) / 32 + 1) * 32)
        // A word that springs grows beyond its line.
        let half = layout.width * 0.54 + margin
        let far = point.map { min(max($0.x, -0.2), 1.2) * canvas.width } ?? middle
        scene.x = max(0, Int((min(middle - half, far - margin) / 32).rounded(.down)) * 32)
        scene.width = min(Int(canvas.width), Int((max(middle + half, far + margin) / 32).rounded(.up)) * 32) - scene.x
        return scene.width > 0 && scene.height > 0 ? scene : nil
    }

    private static func rounded(_ value: CGFloat, _ steps: CGFloat) -> CGFloat { (value * steps).rounded() / steps }

    /// Finer than the eye and than the eight bits of the picture
    private static func rounded(_ value: Double) -> Double { (min(max(value, 0), 1) * 1024).rounded() / 1024 }

    func draw(_ scene: TextScene) -> CaptionBitmap? {
        let bytesPerRow = scene.width * 4
        var data = Data(count: bytesPerRow * scene.height)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let isDrawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: scene.width, height: scene.height, bitsPerComponent: 8,
                                          bytesPerRow: bytesPerRow, space: space, bitmapInfo: info) else { return false }
            // Block origin: lower middle of the layout in the y-up bitmap.
            context.translateBy(x: scene.middle - CGFloat(scene.x), y: CGFloat(scene.height) - (scene.bottom - CGFloat(scene.y)))
            for step in scene.steps { draw(step, of: scene.setting, in: context) }
            return true
        }
        guard isDrawn else { return nil }
        return CaptionBitmap(x: scene.x, y: scene.y, width: scene.width, height: scene.height, bytesPerRow: bytesPerRow, data: data)
    }

    /// - Parameters:
    ///   - extra: spread between the letters while they come together
    ///   - widest: room for spread letters
    private func setting(_ cue: CaptionCue, _ style: CaptionStyle, _ canvas: CGSize, _ aspect: AspectPreset, extra: CGFloat = 0, widest: CGFloat = 0) -> Setting {
        let fontSize = CGFloat(style.size) * min(canvas.width, canvas.height)
        let key = Setting.Key(cue: cue, style: style, fontSize: fontSize, tracking: CGFloat(style.tracking) * fontSize + extra, maximumWidth: Self.maximumWidth(style, canvas, aspect), widest: extra > 0 ? widest : 0, fonts: library.revision)
        if let index = settings.lastIndex(where: { $0.key == key }) {
            let known = settings.remove(at: index)
            settings.append(known)
            return known
        }
        let written = style.cased(cue)
        let new = Setting(key, written, makeLayout(cue: written, style: style, fontSize: fontSize, tracking: key.tracking, maximumWidth: key.maximumWidth, widest: key.widest))
        settings.append(new)
        if settings.count > 24 { settings.removeFirst() }
        return new
    }

    /// Resting place of the text block in canvas pixels, y down.
    func bounds(cue: CaptionCue, style: CaptionStyle, canvasWidth: Int, canvasHeight: Int, aspect: AspectPreset) -> CGRect? {
        guard !cue.words.isEmpty else { return nil }
        let canvas = CGSize(width: canvasWidth, height: canvasHeight)
        let setting = setting(cue, style, canvas, aspect)
        let (layout, fontSize) = (setting.layout, setting.fontSize)
        guard layout.width > 0 else { return nil }
        let text = CGRect(x: Self.middle(of: layout, style, canvas, aspect) - layout.width / 2, y: Self.top(of: layout, style, canvas, aspect), width: layout.width, height: layout.height)
        return style.hasLabel ? text.insetBy(dx: -fontSize * Self.labelPadding, dy: -fontSize * 0.14) : text
    }

    /// Space between a label and its letters in em of the first line, the same for every line so that the labels end at one edge
    private static let labelPadding: CGFloat = 0.38
    /// How far a label reaches below and above the baseline of its letters, in em: tails and accents, and air around them
    private static let (labelBelow, labelAbove): (CGFloat, CGFloat) = (0.36, 0.98)

    private static func maximumWidth(_ style: CaptionStyle, _ canvas: CGSize, _ aspect: AspectPreset) -> CGFloat {
        let insets = aspect.safeInsets
        let safeWidth = canvas.width * CGFloat(1 - 2 * max(insets.leading, insets.trailing))
        return (style.animation == .behindSpeakerChapter ? canvas.width * 0.96 : safeWidth) * CGFloat(style.wrapWidth)
    }

    /// Texts at an edge keep that edge, however long they are.
    private static func middle(of layout: Layout, _ style: CaptionStyle, _ canvas: CGSize, _ aspect: AspectPreset) -> CGFloat {
        let insets = aspect.safeInsets
        let padding = style.hasLabel ? CGFloat(style.size) * min(canvas.width, canvas.height) * labelPadding : 0
        return switch style.side {
        case .leading: canvas.width * CGFloat(insets.leading) + padding + layout.width / 2
        case .trailing: canvas.width * CGFloat(1 - insets.trailing) - padding - layout.width / 2
        case nil: canvas.width / 2
        }
    }

    /// How far the caption makes room for titles, as a part of the height. It glides, so nothing jumps.
    func evasion(of cue: CaptionCue, style: CaptionStyle, titles: [RenderSnapshot.Text], at time: Double, canvasWidth: Int, canvasHeight: Int, aspect: AspectPreset) -> Double {
        let glide = 0.3
        let near = titles.filter { $0.style.animation != .behindSpeakerChapter && time > $0.cue.start - glide && time < $0.cue.end + glide && cue.end > $0.cue.start && cue.start < $0.cue.end }
        guard !near.isEmpty, let box = bounds(cue: cue, style: style, canvasWidth: canvasWidth, canvasHeight: canvasHeight, aspect: aspect) else { return 0 }
        let size = CGSize(width: canvasWidth, height: canvasHeight)
        func share(_ box: CGRect) -> CGRect { CGRect(x: box.minX / size.width, y: box.minY / size.height, width: box.width / size.width, height: box.height / size.height) }
        var places: [CGRect] = []
        var amount = 0.0
        for title in near {
            guard let place = bounds(cue: title.cue, style: title.style, canvasWidth: canvasWidth, canvasHeight: canvasHeight, aspect: aspect) else { continue }
            let moved = title.transform.value(at: min(max(time, title.cue.start), title.cue.end) - title.cue.start)
            places.append(share(place).offsetBy(dx: CGFloat(moved.x), dy: CGFloat(moved.y)))
            let presence = min((time - title.cue.start + glide) / glide, (title.cue.end + glide - time) / glide, 1)
            if TextRules.evasion(of: share(box), from: places, top: 0, bottom: 1) != 0 { amount = max(amount, CubicBezierCurve.easeInOut.value(at: presence)) }
        }
        let insets = aspect.safeInsets
        return TextRules.evasion(of: share(box), from: places, top: insets.top, bottom: 1 - (aspect.isVertical ? insets.bottom : 0.03)) * amount
    }

    /// Kept between the safe areas.
    private static func top(of layout: Layout, _ style: CaptionStyle, _ canvas: CGSize, _ aspect: AspectPreset) -> CGFloat {
        let center = canvas.height * CGFloat(style.verticalPosition)
        let isSubtitle = style.verticalPosition > 0.9 && !aspect.isVertical
        let lowest = canvas.height * CGFloat(1 - (isSubtitle ? 0.04 : aspect.safeInsets.bottom))
        return min(max(center - layout.middle, canvas.height * CGFloat(aspect.safeInsets.top)), max(lowest - layout.height, canvas.height * 0.02))
    }

    // MARK: Layout

    private func makeLayout(cue: CaptionCue, style: CaptionStyle, fontSize: CGFloat, tracking: CGFloat, maximumWidth: CGFloat, widest limit: CGFloat, isFitted: Bool = false) -> Layout {
        let regular = library.font(style.fontID, weight: style.weight, italic: style.italic, size: fontSize)
        // Serif letters are smaller at the same size: a small optical correction.
        let accent = library.font(style.accentFontID, weight: min(style.weight, 500), italic: true, size: fontSize * 1.08)
        let hasKeyword = cue.words.contains(where: \.isEmphasized)
        // The italic swap changes widths, so it stays on chosen words; without one the longest word is used.
        let longest = cue.words.max { $0.text.count < $1.text.count }?.id
        let natural = CGFloat(style.tracking) * fontSize

        var words = cue.words.map { word -> Word in
            let isSwapped = style.animation == .editorialItalicSwap && (hasKeyword ? word.isEmphasized : word.id == longest)
            let line = word.line ?? 0
            if line > 0, let second = style.secondLine {
                let size = fontSize * CGFloat(second.scale)
                let font = library.font(second.fontID, weight: second.weight, italic: false, size: size)
                return Word(word: word, font: font, width: measure(word.room ?? word.text, font, 0, inCells: word.room != nil), isDecorated: false, size: size, line: line, isSecond: true)
            }
            let isDecorated = isSwapped || (style.animation.decoratesWord && (style.emphasis == .activeWord || word.isEmphasized))
            let font = isSwapped ? accent : regular
            return Word(word: word, font: font, width: measure(word.room ?? word.text, font, natural, inCells: word.room != nil), isDecorated: isDecorated, size: fontSize, line: line, isSecond: false)
        }
        // A single word cannot be wrapped, so a too long one makes the text smaller.
        if let widest = words.map(\.width).max(), widest > maximumWidth * 1.001, maximumWidth > 0 {
            let factor = maximumWidth / widest * 0.995
            return makeLayout(cue: cue, style: style, fontSize: fontSize * factor, tracking: tracking * factor, maximumWidth: maximumWidth, widest: limit, isFitted: isFitted)
        }
        let spaceWidth = measure(" ", regular, natural)
        let secondSpace = words.first(where: \.isSecond).map { measure(" ", $0.font, 0) } ?? spaceWidth
        func space(_ word: Word) -> CGFloat { word.isSecond ? secondSpace : spaceWidth }
        func width(_ range: Range<Int>) -> CGFloat { range.reduce(CGFloat(0)) { $0 + words[$1].width } + space(words[range.lowerBound]) * CGFloat(range.count - 1) }

        // One-letter words belong to the next one.
        var units: [Range<Int>] = []
        for index in words.indices {
            if let last = units.last, words[index].line == words[index - 1].line, TextRules.clings(words[index - 1].word.text), width(last.lowerBound..<index + 1) <= maximumWidth {
                units[units.count - 1] = last.lowerBound..<index + 1
            } else {
                units.append(index..<index + 1)
            }
        }
        // Points of a list begin with a number or a dot, and their further lines stand below the text of the first one.
        let marks = style.listMark.flatMap { mark in style.side == .leading && (words.last?.line ?? 0) > 0 ? mark : nil }
        func hasMark(_ word: Word) -> Bool { marks != nil && !word.isSecond }
        let indent = marks.map { mark in measure(mark == .number ? "\((words.last?.line ?? 0) + 1)." : "•", regular, natural) + fontSize * 0.36 } ?? 0
        // As few lines as possible, and those as even as possible.
        var lines: [Range<Int>] = []
        for number in Set(words.map(\.line)).sorted() {
            let own = units.filter { words[$0.lowerBound].line == number }
            guard let first = own.first else { continue }
            let room = maximumWidth - (hasMark(words[first.lowerBound]) ? indent : 0)
            let widths = TextRules.lines(count: own.count, room: Double(room)) { Double(width(own[$0.lowerBound].lowerBound..<own[$0.upperBound - 1].upperBound)) }
            lines += widths.map { own[$0.lowerBound].lowerBound..<own[$0.upperBound - 1].upperBound }
        }

        // A long quote in a narrow film becomes a little smaller before it becomes a tower.
        if !isFitted, lines.count > 4, style.animation != .behindSpeakerChapter {
            for factor in [0.9, 0.8] as [CGFloat] {
                let smaller = makeLayout(cue: cue, style: style, fontSize: fontSize * factor, tracking: tracking * factor, maximumWidth: maximumWidth, widest: limit, isFitted: true)
                if smaller.lineCount < lines.count { return smaller }
            }
        }

        // The spread letters of an entrance stay in the picture.
        var extra = tracking - natural
        if extra > 0 {
            for line in lines where !words[line.lowerBound].isSecond {
                let letters = CGFloat(line.reduce(line.count - 1) { $0 + words[$1].word.text.count })
                extra = min(extra, max(0, (limit - width(line)) / max(letters, 1)))
            }
        }
        let spread = natural + extra
        func regularFont(_ line: Range<Int>) -> CTFont { words[line.lowerBound].isSecond ? words[line.lowerBound].font : regular }
        // Distances of the baselines from the top
        var depths: [CGFloat] = []
        var depth: CGFloat = 0
        for (index, line) in lines.enumerated() {
            let ascent = CTFontGetAscent(regularFont(line))
            if index == 0 { depth = ascent } else {
                let (above, below) = (words[lines[index - 1].lowerBound], words[line.lowerBound])
                // Measured in letters, not in the metrics of the font: some display fonts carry a lot of air. Long tails still need some of it.
                let letters = (above.size * 0.28 + below.size * 0.78) * CGFloat(style.lineSpacing)
                let metrics = (CTFontGetDescent(regularFont(lines[index - 1])) + ascent) * 0.72 * CGFloat(style.lineSpacing)
                var step = max(letters, metrics)
                let isLabelled = (above.isSecond ? style.secondLine?.boxColor : style.boxColor) != nil && (below.isSecond ? style.secondLine?.boxColor : style.boxColor) != nil
                if isLabelled { step = max(step, above.size * Self.labelBelow + below.size * Self.labelAbove + fontSize * 0.05) }
                // The role below a name keeps clear of the tails of the name.
                if below.isSecond, !above.isSecond, !isLabelled {
                    // A number has no tails: what explains it stands close.
                    let isNumber = lines[index - 1].allSatisfy { !words[$0].word.text.contains(where: \.isLetter) }
                    if isNumber { step = (below.size * 0.78 + min(above.size, below.size) * 0.7) * CGFloat(style.lineSpacing) } else { step += fontSize * 0.22 }
                }
                // Points of a list stand apart, the lines of one point stay together.
                if style.lineDelay != nil, above.line != below.line, !below.isSecond { step += fontSize * 0.34 }
                depth += step
            }
            depths.append(depth)
        }
        let height = depth + (lines.last.map { CTFontGetDescent(regularFont($0)) } ?? 0)
        let animatedSpace = extra == 0 ? spaceWidth : measure(" ", regular, spread)
        if extra != 0 {
            for index in words.indices where !words[index].isSecond { words[index].width = measure(words[index].word.room ?? words[index].word.text, words[index].font, spread, inCells: words[index].word.room != nil) }
        }
        let widths = lines.map { line in line.reduce(CGFloat(0)) { $0 + words[$1].width } + (words[line.lowerBound].isSecond ? secondSpace : animatedSpace) * CGFloat(line.count - 1) + (hasMark(words[line.lowerBound]) ? indent : 0) }
        let blockWidth = widths.max() ?? 0
        for (lineIndex, line) in lines.enumerated() {
            var x = switch style.side {
            case .leading: -blockWidth / 2 + (hasMark(words[line.lowerBound]) ? indent : 0)
            case .trailing: blockWidth / 2 - widths[lineIndex]
            case nil: -widths[lineIndex] / 2
            }
            for index in line {
                words[index].x = x
                words[index].baseline = height - depths[lineIndex]
                x += words[index].width + (words[index].isSecond ? secondSpace : animatedSpace)
                // A running number keeps its last digit in place.
                if words[index].word.room != nil { words[index].x += max(0, words[index].width - measure(words[index].word.text, words[index].font, words[index].isSecond ? 0 : spread, inCells: true)) }
            }
        }
        if let marks {
            var marked: [Word] = []
            for word in words {
                if hasMark(word), word.line != marked.last?.line {
                    let text = marks == .number ? "\(word.line + 1)." : "•"
                    var mark = Word(word: word.word, font: regular, width: measure(text, regular, natural), isDecorated: false, size: fontSize, line: word.line, isSecond: false, isMark: true, x: -blockWidth / 2, baseline: word.baseline)
                    mark.word.text = text
                    marked.append(mark)
                }
                marked.append(word)
            }
            words = marked
        }
        // The eye takes the letters for the middle, not the air that the font keeps above and below them.
        let capitals = lines.first.map { CTFontGetCapHeight(regularFont($0)) } ?? 0
        let middle = ((depths.first ?? 0) - capitals + (depths.last ?? 0)) / 2
        return Layout(words: words, lineCount: lines.count, width: blockWidth, height: height, tracking: spread, middle: middle)
    }

    private func attributes(_ font: CTFont, _ tracking: CGFloat, _ color: CGColor) -> [NSAttributedString.Key: Any] {
        [NSAttributedString.Key(kCTFontAttributeName as String): font,
         NSAttributedString.Key(kCTKernAttributeName as String): tracking,
         NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
    }

    private func measure(_ text: String, _ font: CTFont, _ tracking: CGFloat, inCells: Bool = false) -> CGFloat {
        let letters = lettering(text, font, tracking, CGColor(gray: 1, alpha: 1), inCells: inCells)
        let line = CTLineCreateWithAttributedString(letters)
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// The digits of a running number all take the width of the widest one, so nothing shakes while they change.
    private func lettering(_ text: String, _ font: CTFont, _ tracking: CGFloat, _ color: CGColor, inCells: Bool) -> NSAttributedString {
        guard inCells else { return NSAttributedString(string: text, attributes: attributes(font, tracking, color)) }
        let widths = (0...9).map { measure(String($0), font, 0) }
        let widest = widths.max() ?? 0
        let characters = Array(text)
        let sides = characters.map { character -> CGFloat in
            guard character.isASCII, let digit = character.wholeNumberValue else { return 0 }
            return (widest - widths[digit]) / 2
        }
        let result = NSMutableAttributedString(string: "")
        for (index, character) in characters.enumerated() {
            let next = index + 1 < sides.count ? sides[index + 1] : 0
            result.append(NSAttributedString(string: String(character), attributes: attributes(font, tracking + sides[index] + next, color)))
        }
        return result
    }

    // MARK: Drawing

    private func cgColor(_ color: RGBAColor, _ alpha: Double = 1) -> CGColor {
        CGColor(colorSpace: space, components: [color.red, color.green, color.blue, color.alpha * alpha]) ?? CGColor(gray: 1, alpha: 1)
    }

    private func steps(of setting: Setting, at now: Double, timing: TextTiming, spring: SpringSolver) -> [TextScene.Step] {
        let (layout, cue, style) = (setting.layout, setting.cue, setting.style)
        var steps: [TextScene.Step] = []
        let duration = cue.end - cue.start
        let isTitle = cue.isTitle == true
        // Every caption leaves softly; a title takes its entrance back.
        let exit = timing.fade(at: now)
        func moment(_ word: Word) -> Double { Self.moment(of: word, in: cue, timing, at: now) }
        let count = layout.words.count
        let characters = max(1, cue.words.reduce(0) { $0 + $1.text.count })

        if style.sharesLabel, layout.words.contains(where: \.isSecond) {
            let alpha = Self.rounded(entrance(timing.local(line: 0, at: now)) * exit)
            if alpha > 0.002 { steps.append(.plate(alpha: alpha)) }
        } else {
            for line in Self.lines(of: layout) {
                let first = layout.words[line[0]]
                guard (first.isSecond ? style.secondLine?.boxColor : style.boxColor) != nil else { continue }
                let alpha = Self.rounded(entrance(timing.local(line: first.line, at: now)) * exit)
                if alpha > 0.002 { steps.append(.box(line: line[0], alpha: alpha)) }
            }
        }

        // Marker strokes lie under all letters, including those of neighbouring words.
        if style.animation == .markerHighlight {
            for (index, word) in layout.words.enumerated() where word.isDecorated {
                let time = moment(word)
                let grow = Self.rounded(CubicBezierCurve.cinematic.value(at: (time - word.word.start + 0.05) / 0.38))
                let fade = style.emphasis == .activeWord ? CubicBezierCurve.easeInOut.value(at: (word.word.end + 0.35 - time) / 0.25) : 1
                let alpha = Self.rounded(0.82 * fade * exit)
                if grow > 0, alpha > 0.002 { steps.append(.marker(word: index, progress: grow, alpha: alpha)) }
            }
        }

        let hand = HandPace(cue)
        var written = 0
        for (index, word) in layout.words.enumerated() {
            let time = moment(word)
            let local = time - cue.start
            let fontSize = word.size
            if timing.writesLineByLine, index > 0, layout.words[index - 1].line != word.line { written = 0 }
            var alpha = exit
            var y: CGFloat = 0
            var scale: CGFloat = 1
            var color = plainColor(of: word, style)
            let plain = color
            var glow: Double = 0
            let activity = self.activity(of: word.word, at: time)

            switch style.animation {
            case .fadeLift:
                let start = local - Double(index) * min(0.045, 0.35 / Double(count))
                alpha *= CubicBezierCurve.easeOut.value(at: start / 0.40)
                y = -fontSize * 0.28 * CGFloat(1 - spring.value(at: start))
            case .baselineReveal:
                let start = local - Double(index) * min(0.06, 0.45 / Double(count))
                y = -reveal(of: word).height * CGFloat(1 - CubicBezierCurve.easeOut.value(at: start / 0.7))
            case .trackingCollapse:
                alpha *= CubicBezierCurve.easeInOut.value(at: local / 0.55)
            case .typewriterSoft:
                // The whole phrase is written within 60 % of its time, at most at 22 characters per second.
                let pace = max(Double(characters) / max(duration * 0.6, 0.2), 22)
                let length = word.word.text.count
                // One letter more than there is: then the last one has fully come.
                let visible = (min(local * pace - Double(written), Double(length + 1)) * 64).rounded() / 64
                alpha = Self.rounded(alpha)
                if visible > 0, alpha > 0.002 { steps.append(.typed(word: index, visible: visible, alpha: alpha)) }
                written += length
                continue
            case .handwriting:
                // The hand stays at its pace; words of a caption come with the voice.
                let share = isTitle ? hand.share(of: word.word, at: local, before: written) : HandPace.share(of: word.word, spokenAt: time)
                written += word.word.text.count + 1
                alpha = Self.rounded(alpha)
                if share > 0, share < 1, alpha > 0.002 { steps.append(.written(word: index, progress: Self.rounded(share), alpha: alpha)) }
                guard share >= 1 else { continue }
            case .activeWordGlow:
                alpha *= entrance(local)
                let amount = word.isDecorated ? (style.emphasis == .activeWord ? activity : reached(word.word, time)) : 0
                color = plain.mixed(with: style.accentColor, amount)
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
                    color = plain.mixed(with: RGBAColor(hex: 0x1A1712), covered)
                }
            case .popWord:
                // Titles have no spoken times: their words follow each other quickly.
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
                color = plain.mixed(with: style.accentColor, amount)
            case .behindSpeakerChapter:
                alpha *= CubicBezierCurve.easeInOut.value(at: local / 0.9) * 0.94
                scale = 0.97 + 0.03 * CGFloat(spring.value(at: local * 0.6))
            }

            alpha = Self.rounded(alpha)
            if alpha > 0.002 {
                steps.append(.word(index, color: color, alpha: alpha, y: Self.rounded(y, 64), scale: Self.rounded(scale, 8192), rises: style.animation == .baselineReveal, glow: Self.rounded(glow)))
            }

            guard word.isDecorated, style.animation == .activeWordUnderline || style.animation == .handDrawnUnderline else { continue }
            let grow = Self.rounded(CubicBezierCurve.cinematic.value(at: (time - word.word.start) / max(0.22, min(0.45, word.word.end - word.word.start))))
            let fade = Self.rounded((style.emphasis == .activeWord ? CubicBezierCurve.easeInOut.value(at: (word.word.end + 0.30 - time) / 0.25) : 1) * exit)
            guard grow > 0, fade > 0.002 else { continue }
            steps.append(style.animation == .activeWordUnderline ? .underline(word: index, progress: grow, alpha: fade) : .stroke(word: index, progress: grow, alpha: fade))
        }
        return steps
    }

    private func draw(_ step: TextScene.Step, of setting: Setting, in context: CGContext) {
        let (layout, style) = (setting.layout, setting.style)
        switch step {
        case .leader(let point, let dot, let first, let second, let alpha):
            draw(leaderTo: point, layout, style: style, dot: dot, first: first, second: second, alpha: alpha, fontSize: setting.fontSize, in: context)
        case .box(let line, let alpha):
            drawBox(line: line, layout, style: style, alpha: alpha, fontSize: setting.fontSize, in: context)
        case .plate(let alpha):
            drawPlate(layout, style: style, alpha: alpha, fontSize: setting.fontSize, in: context)
        case .marker(let index, let progress, let alpha):
            let word = layout.words[index]
            EmphasisDecorator.marker(in: context, word: rect(word, setting.fontSize), baseline: word.baseline, fontSize: setting.fontSize, progress: progress, color: cgColor(style.accentColor, alpha), seed: seed(word))
        case .word(let index, let color, let alpha, let y, let scale, let rises, let glow):
            let word = layout.words[index]
            drawWord(word, style: style, tracking: word.isSecond ? 0 : layout.tracking, color: color, alpha: alpha, y: y, scale: scale, clip: rises ? reveal(of: word) : nil, glow: glow, in: context)
        case .typed(let index, let visible, let alpha):
            let word = layout.words[index]
            drawTyped(word, visible: visible, style: style, color: plainColor(of: word, style), tracking: word.isSecond ? 0 : layout.tracking, alpha: alpha, in: context)
        case .written(let index, let progress, let alpha):
            let word = layout.words[index]
            drawWritten(word, progress: progress, style: style, color: plainColor(of: word, style), tracking: word.isSecond ? 0 : layout.tracking, alpha: alpha, in: context)
        case .underline(let index, let progress, let alpha):
            let word = layout.words[index]
            EmphasisDecorator.underline(in: context, word: rect(word, word.size), baseline: word.baseline, fontSize: word.size, progress: progress, color: cgColor(style.accentColor, alpha))
        case .stroke(let index, let progress, let alpha):
            let word = layout.words[index]
            EmphasisDecorator.handDrawnUnderline(in: context, word: rect(word, word.size), baseline: word.baseline, fontSize: word.size, progress: progress, color: cgColor(style.accentColor, alpha), seed: seed(word))
        }
    }

    private func plainColor(of word: Word, _ style: CaptionStyle) -> RGBAColor {
        word.isMark ? style.accentColor : word.isSecond ? style.secondLine?.textColor ?? style.textColor : style.textColor
    }

    /// Words of a title have no spoken times: they follow the movement of their line.
    private static func moment(of word: Word, in cue: CaptionCue, _ timing: TextTiming, at now: Double) -> Double {
        cue.isTitle == true ? cue.start + timing.local(line: word.line, at: now) : now
    }

    /// Places of the words that stand in one line, from the top
    private static func lines(of layout: Layout) -> [[Int]] {
        Dictionary(grouping: layout.words.indices) { layout.words[$0].baseline }.sorted { $0.key > $1.key }.map(\.value)
    }

    /// Letters come out of an invisible line below the longest tail of the font.
    private func reveal(of word: Word) -> CGRect {
        let tail = max(CTFontGetDescent(word.font), -CTFontGetBoundingBox(word.font).minY) + word.size * 0.04
        return CGRect(x: word.x - word.size * 0.3, y: word.baseline - tail, width: word.width + word.size * 0.6, height: tail + max(CTFontGetAscent(word.font), word.size) + word.size * 0.2)
    }

    /// How much of each word is there already, when the words come one after another
    private func shares(of layout: Layout, style: CaptionStyle, cue: CaptionCue, timing: TextTiming, moment: (Word) -> Double) -> [CGFloat]? {
        switch style.animation {
        case .popWord:
            return layout.words.enumerated().map { index, word in
                let lead: Double = cue.isTitle == true ? -0.06 * Double(index) : 0.03
                return CGFloat(min(max((moment(word) - word.word.start + lead) / 0.2, 0), 1))
            }
        case .typewriterSoft:
            let characters = max(1, cue.words.reduce(0) { $0 + $1.text.count })
            let pace = max(Double(characters) / max((cue.end - cue.start) * 0.6, 0.2), 22)
            var written = 0
            return layout.words.enumerated().map { index, word in
                if timing.writesLineByLine, index > 0, layout.words[index - 1].line != word.line { written = 0 }
                let visible = (moment(word) - cue.start) * pace - Double(written)
                written += word.word.text.count
                return CGFloat(min(max(visible / Double(max(1, word.word.text.count)), 0), 1))
            }
        case .handwriting:
            let hand = HandPace(cue)
            var written = 0
            return layout.words.enumerated().map { index, word in
                guard cue.isTitle == true else { return CGFloat(HandPace.share(of: word.word, spokenAt: moment(word))) }
                if timing.writesLineByLine, index > 0, layout.words[index - 1].line != word.line { written = 0 }
                defer { written += word.word.text.count + 1 }
                return CGFloat(hand.share(of: word.word, at: moment(word) - cue.start, before: written))
            }
        default: return nil
        }
    }

    /// Soft patches behind lines without a label: letters stay readable on a bright place without a hard contour.
    /// One shape holds all lines; letters of a very different brightness get a second one.
    /// - Returns: with the opacity of the moment
    func patches(for scene: TextScene, at now: Double, shade: RGBAColor?) -> [(patch: TextPatch, opacity: Double)] {
        let (layout, cue, style) = (scene.setting.layout, scene.setting.cue, scene.setting.style)
        guard let strength = style.backing, strength > 0.01 else { return [] }
        let timing = TextTiming(cue, style)
        let exit = timing.fade(at: now)
        let shares = shares(of: layout, style: style, cue: cue, timing: timing) { Self.moment(of: $0, in: cue, timing, at: now) }
        var groups: [(color: RGBAColor, em: CGFloat, lines: [(rest: CGRect, width: CGFloat, alpha: Double)])] = []
        for places in Self.lines(of: layout) {
            let words = places.map { layout.words[$0] }
            let first = words[0]
            guard (first.isSecond ? style.secondLine?.boxColor : style.boxColor) == nil else { continue }
            // It follows the letters, it does not announce them.
            let alpha = CubicBezierCurve.easeInOut.value(at: timing.local(line: first.line, at: now) / 0.6) * exit * Double(shares?[places[0]] ?? 1)
            let left = words.map(\.x).min() ?? 0
            let right = words.map { $0.x + $0.width }.max() ?? 0
            var reached = right
            if let shares {
                // It grows with the words that are there; the others are not announced.
                reached = left
                for place in places { reached += max(0, layout.words[place].x + layout.words[place].width - reached) * shares[place] }
            }
            let rest = CGRect(x: scene.middle + left, y: scene.bottom - first.baseline - first.size * 0.7, width: right - left, height: first.size * 0.8)
            let color = TextShade.color(shade, behind: first.isSecond ? style.secondLine?.textColor ?? style.textColor : style.textColor)
            let index = groups.firstIndex { $0.color == color } ?? groups.count
            if index == groups.count { groups.append((color, 0, [])) }
            groups[index].em = max(groups[index].em, first.size)
            groups[index].lines.append((rest, reached - left, alpha))
        }
        return groups.compactMap { group in
            guard let shown = group.lines.map(\.alpha).max(), shown > 0.002, let patch = TextPatch(lines: group.lines.map { ($0.rest, $0.width, $0.alpha / shown) }, em: group.em, color: group.color) else { return nil }
            return (patch, shown * TextShade.opacity(strength: strength, height: patch.height(inEm: group.em)))
        }
    }

    /// One label around a name and its role, with a thin bar in the accent colour at the left edge.
    private func drawPlate(_ layout: Layout, style: CaptionStyle, alpha: Double, fontSize: CGFloat, in context: CGContext) {
        guard let color = style.boxColor, let first = layout.words.max(by: { $0.baseline < $1.baseline }), let last = layout.words.min(by: { $0.baseline < $1.baseline }) else { return }
        let left = layout.words.map(\.x).min() ?? 0
        let right = layout.words.map { $0.x + $0.width }.max() ?? 0
        let (padding, bottom) = (fontSize * Self.labelPadding, last.baseline - last.size * 0.27 - fontSize * 0.2)
        let plate = CGRect(x: left - padding, y: bottom, width: right - left + padding * 2, height: first.baseline + first.size * Self.labelAbove - bottom)
        context.saveGState()
        defer { context.restoreGState() }
        context.addPath(CGPath(roundedRect: plate, cornerWidth: fontSize * 0.07, cornerHeight: fontSize * 0.07, transform: nil))
        context.clip()
        context.setFillColor(cgColor(color, alpha))
        context.fill(plate)
        // Three pixels beside a usual name in a film of 1080 lines
        context.setFillColor(cgColor(style.accentColor, alpha))
        context.fill(CGRect(x: plate.minX, y: plate.minY, width: max(1, fontSize * 0.052), height: plate.height))
    }

    /// One label per line, like strips of tape.
    private func drawBox(line: Int, _ layout: Layout, style: CaptionStyle, alpha: Double, fontSize: CGFloat, in context: CGContext) {
        let first = layout.words[line]
        guard let color = first.isSecond ? style.secondLine?.boxColor : style.boxColor else { return }
        let words = layout.words.filter { $0.baseline == first.baseline }
        let (padding, size) = (fontSize * Self.labelPadding, first.size)
        let left = words.map(\.x).min() ?? 0
        let right = words.map { $0.x + $0.width }.max() ?? 0
        context.setFillColor(cgColor(color, alpha))
        let box = CGRect(x: left - padding, y: first.baseline - size * Self.labelBelow, width: right - left + padding * 2, height: size * (Self.labelBelow + Self.labelAbove))
        context.addPath(CGPath(roundedRect: box, cornerWidth: size * 0.07, cornerHeight: size * 0.07, transform: nil))
        context.fillPath()
    }

    /// First the point, then the line to the text, then the line below it.
    private func leader(to point: CGPoint, local: Double, alpha: Double) -> TextScene.Step? {
        let alpha = Self.rounded(alpha)
        guard local > 0, alpha > 0.002 else { return nil }
        return .leader(to: point, dot: Self.rounded(CubicBezierCurve.easeOut.value(at: local / 0.3)), first: Self.rounded(CubicBezierCurve.cinematic.value(at: (local - 0.08) / 0.3)),
                       second: Self.rounded(CubicBezierCurve.cinematic.value(at: (local - 0.32) / 0.35)), alpha: alpha)
    }

    /// - Parameter point: from the lower middle of the text, y up
    private func draw(leaderTo point: CGPoint, _ layout: Layout, style: CaptionStyle, dot: Double, first: Double, second: Double, alpha: Double, fontSize: CGFloat, in context: CGContext) {
        let ink = cgColor(style.accentColor, alpha)
        let isLeft = point.x < 0
        // Below the text, or above it when the point lies higher.
        let edge = point.y > layout.height / 2 ? layout.height + fontSize * 0.06 : -fontSize * 0.12
        let near = CGPoint(x: isLeft ? -layout.width / 2 : layout.width / 2, y: edge)
        let far = CGPoint(x: -near.x, y: near.y)
        func between(_ a: CGPoint, _ b: CGPoint, _ share: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * CGFloat(share), y: a.y + (b.y - a.y) * CGFloat(share)) }
        context.saveGState()
        defer { context.restoreGState() }
        // The thin line crosses bright and dark places, so it carries its own contrast.
        let isLight = style.accentColor.red * 0.3 + style.accentColor.green * 0.6 + style.accentColor.blue * 0.1 > 0.45
        context.setShadow(offset: .zero, blur: fontSize * 0.14, color: CGColor(gray: isLight ? 0 : 1, alpha: 0.85))
        context.setStrokeColor(ink)
        context.setFillColor(ink)
        context.setLineWidth(max(1.5, fontSize * 0.055))
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let radius = fontSize * 0.13 * CGFloat(dot)
        context.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        let ring = radius * 2.1
        context.strokeEllipse(in: CGRect(x: point.x - ring, y: point.y - ring, width: ring * 2, height: ring * 2))
        guard first > 0 else { return }
        // The line starts at the ring.
        let length = max(hypot(near.x - point.x, near.y - point.y), 1)
        let from = between(point, near, Double(min(1, ring / length)))
        context.move(to: from)
        context.addLine(to: between(from, near, first))
        if second > 0 { context.addLine(to: between(near, far, second)) }
        context.strokePath()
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

    private func drawWord(_ word: Word, style: CaptionStyle, tracking: CGFloat, color: RGBAColor, alpha: Double, y: CGFloat,
                          scale: CGFloat, clip: CGRect?, glow: Double, in context: CGContext) {
        let fontSize = word.size
        context.saveGState()
        defer { context.restoreGState() }
        if let clip { context.clip(to: clip) }
        context.setAlpha(CGFloat(min(alpha, 1)))
        let center = CGPoint(x: word.x + word.width / 2, y: word.baseline + fontSize * 0.33)
        context.translateBy(x: center.x, y: center.y + y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -center.x, y: -center.y)
        // Low opacity blur instead of an outline.
        if glow > 0.05 {
            context.setShadow(offset: .zero, blur: fontSize * 0.30, color: cgColor(style.accentColor, 0.45 * glow))
        } else {
            context.setShadow(offset: CGSize(width: 0, height: -fontSize * 0.03), blur: fontSize * 0.22, color: CGColor(gray: 0, alpha: CGFloat(max(style.shadowOpacity, FilmPalette.luminance(color) > 0.3 ? TextShade.letterShadow(strength: style.backing ?? 0) : 0))))
        }
        let text = lettering(word.word.text, word.font, tracking, cgColor(color), inCells: word.word.room != nil)
        drawContour(text, at: CGPoint(x: word.x, y: word.baseline), style: style, in: context)
        let line = CTLineCreateWithAttributedString(text)
        context.textPosition = CGPoint(x: word.x, y: word.baseline)
        CTLineDraw(line, context)
    }

    /// The word uncovered up to a soft edge that leans like handwriting, so dots and tails come with their letters.
    private func drawWritten(_ word: Word, progress: Double, style: CaptionStyle, color: RGBAColor, tracking: CGFloat, alpha: Double, in context: CGContext) {
        let (size, lean) = (word.size, 0.25 as CGFloat)
        guard let mask = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 1]) else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: CGRect(x: word.x - size * 0.8, y: word.baseline - size * 1.2, width: word.width + size * 1.6, height: size * 3))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        drawWord(word, style: style, tracking: tracking, color: color, alpha: alpha, y: 0, scale: 1, clip: nil, glow: 0, in: context)
        // Measured along the line of writing at the foot of the letters
        let (from, to, soft) = (word.x - size * 0.55, word.x + word.width + size * 0.4, size * 0.35)
        let front = from + (to + soft - from) * CGFloat(progress)
        let reach = soft / (1 + lean * lean)
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(mask, start: CGPoint(x: front - soft, y: word.baseline), end: CGPoint(x: front - soft + reach, y: word.baseline - reach * lean), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.endTransparencyLayer()
    }

    private func drawTyped(_ word: Word, visible: Double, style: CaptionStyle, color: RGBAColor, tracking: CGFloat, alpha: Double, in context: CGContext) {
        let fontSize = word.size
        let text = NSMutableAttributedString(string: "")
        var written = 0
        for (index, character) in word.word.text.enumerated() {
            // Hidden letters are transparent, not absent, so nothing moves while typing.
            let shown = min(max((visible - Double(index)) / 1.6, 0), 1)
            if shown > 0.5 { written = index + 1 }
            text.append(NSAttributedString(string: String(character), attributes: attributes(word.font, tracking, cgColor(color, shown))))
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
