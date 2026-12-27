import Foundation
import KadrHost

// Letters: the shapes come from the canvas of the window, the measures of a font from its file.

let kCTFontAttributeName: CFString = "NSFont", kCTKernAttributeName: CFString = "NSKern", kCTForegroundColorAttributeName: CFString = "CTForegroundColor"
let kCTStrokeWidthAttributeName: CFString = "NSStrokeWidth", kCTStrokeColorAttributeName: CFString = "NSStrokeColor"

/// Measures of a font file in parts of its size
struct FontMeasures: Sendable {
    var ascent = 0.95, descent = 0.25, capitals = 0.7, lowest = -0.3
    var name: String?
    /// Ranges of letters that the font has
    var letters: [ClosedRange<UInt32>] = []

    init() {}

    init?(_ data: Data) {
        let bytes = [UInt8](data)
        func short(_ at: Int) -> Int { at + 1 < bytes.count ? Int(bytes[at]) << 8 | Int(bytes[at + 1]) : 0 }
        func signed(_ at: Int) -> Int { let value = short(at); return value > 32767 ? value - 65536 : value }
        func long(_ at: Int) -> Int { short(at) << 16 | short(at + 2) }
        guard bytes.count > 12, [0x0001_0000, 0x4F54_544F, 0x7472_7565].contains(long(0)) else { return nil }
        var tables: [String: Int] = [:]
        for index in 0..<short(4) {
            let entry = 12 + index * 16
            guard entry + 16 <= bytes.count else { return nil }
            tables[String(decoding: bytes[entry..<entry + 4], as: UTF8.self)] = long(entry + 8)
        }
        guard let head = tables["head"], let hhea = tables["hhea"], short(head + 18) > 0 else { return nil }
        let unit = Double(short(head + 18))
        ascent = Double(signed(hhea + 4)) / unit
        descent = -Double(signed(hhea + 6)) / unit
        lowest = Double(signed(head + 38)) / unit
        if let os2 = tables["OS/2"], short(os2) >= 2, signed(os2 + 88) > 0 { capitals = Double(signed(os2 + 88)) / unit }
        if let table = tables["name"] {
            let strings = table + short(table + 4)
            // The typographic family first, then the family
            for wanted in [16, 1] where name == nil {
                for index in 0..<short(table + 2) {
                    let entry = table + 6 + index * 12
                    guard short(entry) == 3, short(entry + 6) == wanted else { continue }
                    let (start, length) = (strings + short(entry + 10), short(entry + 8))
                    guard start + length <= bytes.count else { continue }
                    name = String(decoding: stride(from: start, to: start + length - 1, by: 2).map { UInt16(short($0)) }, as: UTF16.self)
                    break
                }
            }
        }
        if let cmap = tables["cmap"] {
            for index in 0..<short(cmap + 2) {
                let table = cmap + long(cmap + 4 + index * 8 + 4)
                if short(table) == 12 {
                    for group in 0..<min(long(table + 12), 20_000) {
                        let entry = table + 16 + group * 12
                        let (first, last) = (UInt32(long(entry)), UInt32(long(entry + 4)))
                        if first <= last { letters.append(first...last) }
                    }
                } else if short(table) == 4 {
                    let count = short(table + 6) / 2
                    for segment in 0..<count {
                        let (last, first) = (UInt32(short(table + 14 + segment * 2)), UInt32(short(table + 16 + count * 2 + segment * 2)))
                        if first <= last { letters.append(first...last) }
                    }
                }
            }
        }
    }

    func has(_ letter: Unicode.Scalar) -> Bool { letters.contains { $0.contains(letter.value) } }
}

final class CTFont: Equatable, @unchecked Sendable {
    /// CSS without the size
    let style: String
    let size: Double
    let measures: FontMeasures
    /// No drawn italic: a light slant
    let isSlanted: Bool

    init(style: String, size: Double, measures: FontMeasures, isSlanted: Bool) { (self.style, self.size, self.measures, self.isSlanted) = (style, size, measures, isSlanted) }
    static func == (a: CTFont, b: CTFont) -> Bool { a.style == b.style && a.size == b.size && a.isSlanted == b.isSlanted }

    nonisolated(unsafe) private static var widths: [String: Double] = [:]
    static func forgetWidths() { widths.removeAll() }

    func width(_ text: String) -> Double {
        let key = style + "\u{1}" + text
        if let known = Self.widths[key] { return known * size / 100 }
        let width = withUTF8(style) { font, length in withUTF8(text) { kadr_js_measure(font, length, $0, $1) } }
        if Self.widths.count > 20_000 { Self.widths.removeAll() }
        Self.widths[key] = width
        return width * size / 100
    }
}

func CTFontGetAscent(_ font: CTFont) -> CGFloat { font.measures.ascent * font.size }
func CTFontGetDescent(_ font: CTFont) -> CGFloat { font.measures.descent * font.size }
func CTFontGetCapHeight(_ font: CTFont) -> CGFloat { font.measures.capitals * font.size }
func CTFontGetBoundingBox(_ font: CTFont) -> CGRect { CGRect(x: 0, y: font.measures.lowest * font.size, width: font.size, height: (font.measures.ascent - font.measures.lowest) * font.size) }

final class CTLine {
    struct Run { var text: String; var font: CTFont; var kern: Double; var color: CGColor?; var strokeWidth: Double; var strokeColor: CGColor?; var width: Double }
    let runs: [Run]
    init(_ string: NSAttributedString) {
        var runs: [Run] = []
        let text = string.string as NSString
        string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { values, range, _ in
            func value<Value>(_ key: CFString, as: Value.Type) -> Value? { values[NSAttributedString.Key(key as String)] as? Value }
            guard range.length > 0, let font = value(kCTFontAttributeName, as: CTFont.self) else { return }
            let piece = text.substring(with: range)
            let kern = Double(value(kCTKernAttributeName, as: CGFloat.self) ?? 0)
            runs.append(Run(text: piece, font: font, kern: kern, color: value(kCTForegroundColorAttributeName, as: CGColor.self),
                            strokeWidth: Double(value(kCTStrokeWidthAttributeName, as: Double.self) ?? Double(value(kCTStrokeWidthAttributeName, as: CGFloat.self) ?? 0)),
                            strokeColor: value(kCTStrokeColorAttributeName, as: CGColor.self), width: font.width(piece) + kern * Double(piece.count)))
        }
        self.runs = runs
    }
}

func CTLineCreateWithAttributedString(_ string: NSAttributedString) -> CTLine { CTLine(string) }
func CTLineGetTypographicBounds(_ line: CTLine, _ ascent: UnsafeMutablePointer<CGFloat>?, _ descent: UnsafeMutablePointer<CGFloat>?, _ leading: UnsafeMutablePointer<CGFloat>?) -> Double {
    line.runs.reduce(0) { $0 + $1.width }
}
func CTLineDraw(_ line: CTLine, _ context: CGContext) {
    var x = context.textPosition.x
    for run in line.runs {
        let (font, fontLength) = context.note(run.font.style)
        let (text, length) = context.note(run.text)
        let color = run.strokeWidth > 0 ? run.strokeColor : run.color
        context.letters([font, fontLength, text, length, x, context.textPosition.y, run.font.size, run.kern, run.font.isSlanted ? 0.2 : 0,
                         color?.red ?? 0, color?.green ?? 0, color?.blue ?? 0, color?.alpha ?? 1, run.strokeWidth > 0 ? run.strokeWidth / 100 * run.font.size : 0])
        x += run.width
    }
}
