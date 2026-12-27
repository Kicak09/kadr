import CoreGraphics
import CoreText
import Foundation

/// Draws the marks of a chart in the quiet lines of the packs.
struct ChartDrawing {
    let spec: ChartSpec
    /// Dark lines for a bright film; a card of its own decides for itself
    let isInk: Bool

    static let usualFont = "Inter"
    private static let weight = 600.0

    /// As drawn, in the order in which they carry the picture. The same ones as in the picture files of the packs.
    static func colors(_ spec: ChartSpec, isInk: Bool) -> (main: RGBAColor, accent: RGBAColor, ground: RGBAColor) {
        let isDark = spec.ground == .none ? isInk : spec.ground == .light
        return (RGBAColor(hex: isDark ? 0x1B1C1F : 0xF5EBD9), RGBAColor(hex: isDark ? 0x9A6A14 : 0xE8C15A), RGBAColor(hex: spec.ground == .light ? 0xF7F3EA : 0x232427))
    }

    /// - Parameter context: origin top left, y down
    func draw(_ parts: [Double], in context: CGContext, size: CGSize) {
        guard size.width > 1, size.height > 1, parts.count == spec.values.count else { return }
        let scale = Double(size.width) / ChartLayout.width
        let colors = Self.colors(spec, isInk: isInk)
        let marks = ChartLayout.marks(spec, ratio: Double(size.width / size.height), parts: parts, measure: Self.measure(spec.font))
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: scale, y: scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for mark in marks {
            let color = mark.tone == .main ? colors.main : mark.tone == .accent ? colors.accent : colors.ground
            switch mark.shape {
            case .path(let points, let isClosed, let width, let fill):
                let path = CGMutablePath()
                path.addLines(between: points)
                if isClosed { path.closeSubpath() }
                if fill > 0 {
                    context.setFillColor(color.cg(alpha: fill * mark.opacity))
                    context.addPath(path)
                    context.fillPath()
                }
                if width > 0 {
                    context.setStrokeColor(color.cg(alpha: mark.opacity))
                    context.setLineWidth(width)
                    context.addPath(path)
                    context.strokePath()
                }
            case .words(let words):
                let font = Self.font(spec.font, words.size)
                let whole = Self.pieces(words.whole, font, nil).reduce(0) { $0 + $1.width }
                let pieces = Self.pieces(words.shown, font, color.cg(alpha: mark.opacity))
                let own = pieces.reduce(0) { $0 + $1.width }
                let left = words.side == .leading ? words.x : words.side == .middle ? words.x - whole / 2 : words.x - whole
                // Units stay where they are while the digits in front of them grow.
                var x = left + whole - own
                context.saveGState()
                context.translateBy(x: 0, y: words.baseline)
                context.scaleBy(x: 1, y: -1)
                context.textMatrix = .identity
                for piece in pieces {
                    if let line = piece.line {
                        context.textPosition = CGPoint(x: x + piece.shift, y: 0)
                        CTLineDraw(line, context)
                    }
                    x += piece.width
                }
                context.restoreGState()
            }
        }
    }

    // MARK: Letters

    private static func font(_ id: String?, _ size: Double) -> CTFont {
        FontLibraryManager.shared.font(id ?? usualFont, weight: weight, italic: false, size: size)
    }

    private struct Piece {
        var line: CTLine?
        var width: Double
        /// A narrow digit stands in the middle of its place.
        var shift = 0.0
    }

    private static func line(_ string: String, _ font: CTFont, _ color: CGColor?) -> (line: CTLine, width: Double) {
        var attributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        if let color { attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color }
        let text = NSAttributedString(string: string, attributes: attributes)
        let line = CTLineCreateWithAttributedString(text)
        return (line, CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// Every digit gets the room of the widest one, whatever the font: a running number does not tremble.
    private static func pieces(_ text: String, _ font: CTFont, _ color: CGColor?) -> [Piece] {
        var (result, word): ([Piece], String) = ([], "")
        func isDigit(_ character: Character) -> Bool { character.isASCII && character.isNumber }
        let cell = text.contains(where: isDigit) ? "0123456789".map { line(String($0), font, nil).width }.max() ?? 0 : 0
        func close() {
            guard !word.isEmpty else { return }
            let (line, width) = line(word, font, color)
            result.append(Piece(line: line, width: width))
            word = ""
        }
        for character in text {
            guard isDigit(character) else { word.append(character); continue }
            close()
            let (line, width) = line(String(character), font, color)
            result.append(Piece(line: line, width: cell, shift: (cell - width) / 2))
        }
        close()
        return result
    }

    /// Widths of the letters at size 1
    static func measure(_ id: String?) -> ChartLayout.Measure {
        let font = font(id, 100)
        return { text in text.isEmpty ? 0 : pieces(text, font, nil).reduce(0) { $0 + $1.width } / 100 }
    }
}

private extension RGBAColor {
    func cg(alpha: Double) -> CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}
