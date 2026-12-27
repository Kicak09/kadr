import Foundation

/// The soft patch behind letters that would get lost on the film. All lengths in em.
enum TextShade {
    /// How far the shape reaches beyond the letters, and how wide it fades out around its edge
    static let side = 0.8, above = 0.5, softness = 0.8
    /// Behind texts nobody has looked at yet
    static let neutral = RGBAColor(red: 0.05, green: 0.05, blue: 0.05)

    /// The shadows of the film as a colour: nearly black, with a trace of their hue.
    /// - Parameter pixels: linear light, from behind the texts
    static func color(from pixels: [SIMD3<Float>]) -> RGBAColor? {
        guard pixels.count >= 8 else { return nil }
        let sorted = pixels.map { SIMD3<Double>($0) }.sorted { light($0) < light($1) }
        let dark = sorted.prefix(max(8, sorted.count / 3))
        let sum = dark.reduce(SIMD3<Double>.zero, +) / Double(dark.count)
        var tone = FilmPalette.lab(linear: sum)
        // The hue counts, not how strong or how light it is there.
        let part = min(1, 0.028 / max(tone.chroma, 1e-6))
        (tone.l, tone.a, tone.b) = (0.18, tone.a * part, tone.b * part)
        let color = FilmPalette.color(tone)
        // Another look at the same film gives the same colour.
        func step(_ value: Double) -> Double { (value * 128).rounded() / 128 }
        return RGBAColor(red: step(color.red), green: step(color.green), blue: step(color.blue))
    }

    /// Dark letters stand on a light patch.
    static func color(_ shade: RGBAColor?, behind ink: RGBAColor) -> RGBAColor {
        ink.red * 0.3 + ink.green * 0.6 + ink.blue * 0.1 > 0.45 ? shade ?? neutral : RGBAColor(hex: 0xFAFAFA)
    }

    /// Opacity of the shape before it is blurred, so that a single line and the outer ones of five stand on the same darkness.
    /// - Parameters:
    ///   - strength: `CaptionStyle.backing`
    ///   - height: of the shape
    static func opacity(strength: Double, height: Double) -> Double {
        min(min(strength / CaptionStyle.automaticBacking * 0.52, 0.8) / coverage(height: height, away: max(0, height / 2 - above - 0.4)), 0.96)
    }

    /// What the blur leaves of the shape at a distance from its middle
    static func coverage(height: Double, away: Double) -> Double {
        func part(_ edge: Double) -> Double { erf(edge / softness / 2.0.squareRoot()) }
        return (part(height / 2 - away) + part(height / 2 + away)) / 2
    }

    /// Shadow of the single letters above the patch
    static func letterShadow(strength: Double) -> Double { min(strength * 0.75, 0.45) }

    private static func light(_ c: SIMD3<Double>) -> Double { c.x * 0.2126 + c.y * 0.7152 + c.z * 0.0722 }
}

/// The patch behind one text as a small picture: it is so soft that it can be enlarged without a trace.
struct TextPatch: Equatable {
    /// Upper left corner on the canvas
    let x: Double, y: Double
    /// Pixels of the picture per pixel of the canvas
    let scale: Double
    let width: Int, height: Int
    private let color: RGBAColor
    private let sigma: Double
    /// In pixels of the picture
    private let shapes: [CGRect]

    /// - Parameters:
    ///   - lines: the letters of every line at rest on the canvas, how wide it is now, and how much of it has come
    ///   - em: size of the letters in pixels
    init?(lines: [(rest: CGRect, width: CGFloat, share: Double)], em: CGFloat, color: RGBAColor) {
        let em = Double(em)
        guard em > 0, let first = lines.first else { return nil }
        let soft = TextShade.softness * em
        let scale = min(1, 6 / soft)
        func grown(_ line: CGRect) -> CGRect { line.insetBy(dx: -TextShade.side * em, dy: -TextShade.above * em) }
        // The room is that of the resting text, so it does not change while the lines come.
        let room = lines.reduce(grown(first.rest)) { $0.union(grown($1.rest)) }.insetBy(dx: -3 * soft, dy: -3 * soft)
        (x, y) = (room.minX.rounded(.down), room.minY.rounded(.down))
        (width, height) = (Int((room.width * scale).rounded(.up)) + 1, Int((room.height * scale).rounded(.up)) + 1)
        guard width <= 4096, height <= 4096 else { return nil }
        let origin = CGPoint(x: x, y: y)
        shapes = lines.compactMap { line in
            guard line.share > 0.002 else { return nil }
            var shape = grown(CGRect(x: line.rest.minX, y: line.rest.minY, width: line.width, height: line.rest.height))
            // A line that is still coming grows out of the one above it.
            shape.size.height *= CGFloat(min(line.share, 1))
            func step(_ value: CGFloat) -> CGFloat { (value * CGFloat(scale) * 32).rounded() / 32 }
            return CGRect(x: step(shape.minX - origin.x), y: step(shape.minY - origin.y), width: step(shape.width), height: step(shape.height))
        }
        (self.scale, self.color, sigma) = (scale, color, soft * scale)
    }

    /// Behind dark letters
    var isLight: Bool { color.red + color.green + color.blue > 1.5 }

    /// Of the whole shape at rest
    func height(inEm em: CGFloat) -> Double { Double(height - 1) / scale / Double(em) - 6 * TextShade.softness }

    /// Red, green, blue and opacity, the colours multiplied by it
    func pixels() -> [Float] {
        var cover = [Float](repeating: 0, count: width * height)
        for shape in shapes {
            for row in max(0, Int(shape.minY))..<max(0, min(height, Int(shape.maxY.rounded(.up)))) {
                let part = min(shape.maxY, CGFloat(row + 1)) - max(shape.minY, CGFloat(row))
                for column in max(0, Int(shape.minX))..<max(0, min(width, Int(shape.maxX.rounded(.up)))) {
                    let value = Float(part * (min(shape.maxX, CGFloat(column + 1)) - max(shape.minX, CGFloat(column))))
                    cover[row * width + column] = max(cover[row * width + column], value)
                }
            }
        }
        cover = blurred(cover, step: 1, length: width, lines: height, stride: width)
        cover = blurred(cover, step: width, length: height, lines: width, stride: 1)
        let tone = [Float(color.red), Float(color.green), Float(color.blue), 1]
        return cover.flatMap { value in tone.map { $0 * value } }
    }

    private func blurred(_ source: [Float], step: Int, length: Int, lines: Int, stride: Int) -> [Float] {
        let reach = Int((sigma * 3).rounded(.up))
        var kernel = (-reach...reach).map { Float(exp(-Double($0 * $0) / (2 * sigma * sigma))) }
        let sum = kernel.reduce(0, +)
        for index in kernel.indices { kernel[index] /= sum }
        var result = source
        for line in 0..<lines {
            for place in 0..<length {
                var value: Float = 0
                for offset in max(-reach, -place)...min(reach, length - 1 - place) {
                    value += source[line * stride + (place + offset) * step] * kernel[offset + reach]
                }
                result[line * stride + place * step] = value
            }
        }
        return result
    }
}
