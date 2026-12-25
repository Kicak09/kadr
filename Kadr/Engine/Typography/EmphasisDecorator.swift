import CoreGraphics
import Foundation

/// Lines and marker strokes around a word. Coordinates have y pointing up, like CoreGraphics.
enum EmphasisDecorator {
    /// Straight underline growing from left to right.
    static func underline(in context: CGContext, word: CGRect, baseline: CGFloat, fontSize: CGFloat, progress: Double, color: CGColor) {
        guard progress > 0 else { return }
        let thickness = max(2, fontSize * 0.055)
        let rect = CGRect(x: word.minX, y: baseline - fontSize * 0.17, width: word.width * progress, height: thickness)
        context.setFillColor(color)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: min(thickness, rect.width) / 2, cornerHeight: min(thickness, rect.width) / 2, transform: nil))
        context.fillPath()
    }

    /// A pen stroke with slight waviness and changing pressure, trimmed to `progress` of its length.
    static func handDrawnUnderline(in context: CGContext, word: CGRect, baseline: CGFloat, fontSize: CGFloat,
                                   progress: Double, color: CGColor, seed: UInt64) {
        guard progress > 0 else { return }
        var random = SeededRandom(seed: seed)
        let start = CGPoint(x: word.minX - fontSize * 0.05, y: baseline - fontSize * CGFloat(0.17 + random.next() * 0.03))
        let end = CGPoint(x: word.maxX + fontSize * 0.09, y: baseline - fontSize * CGFloat(0.13 + random.next() * 0.05))
        let sag = fontSize * CGFloat(0.05 + random.next() * 0.05)
        let c1 = CGPoint(x: start.x + word.width * 0.3, y: start.y - sag)
        let c2 = CGPoint(x: start.x + word.width * 0.7, y: end.y + sag * 0.8)
        let count = max(8, Int(word.width / max(fontSize * 0.08, 1)))
        let visible = Double(count) * min(progress, 1)
        context.setStrokeColor(color)
        context.setLineCap(.round)
        var previous = start
        for step in 1...count where Double(step - 1) < visible {
            // The last piece is shorter, so the tip moves smoothly.
            let t = CGFloat(min(Double(step), visible) / Double(count))
            let u = 1 - t
            var point = CGPoint(x: u * u * u * start.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * end.x,
                                y: u * u * u * start.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * end.y)
            point.y += sin(t * 11 + CGFloat(seed % 7)) * fontSize * 0.008
            let pressure = 0.65 + 0.35 * sin(.pi * min(1, t * 1.15))
            context.setLineWidth(max(1.5, fontSize * 0.06 * pressure))
            context.move(to: previous)
            context.addLine(to: point)
            context.strokePath()
            previous = point
        }
    }

    /// Felt-tip highlighter behind a word: uneven ends, soft colour, no hard box.
    static func marker(in context: CGContext, word: CGRect, baseline: CGFloat, fontSize: CGFloat,
                       progress: Double, color: CGColor, seed: UInt64) {
        guard progress > 0 else { return }
        var random = SeededRandom(seed: seed)
        let pad = fontSize * 0.10
        let left = word.minX - pad
        let width = (word.width + pad * 2) * min(progress, 1)
        let bottom = baseline - fontSize * 0.16
        let top = baseline + fontSize * 0.66
        func wobble(_ amount: CGFloat) -> CGFloat { CGFloat(random.next() - 0.5) * 2 * amount * fontSize }
        let tilt = wobble(0.02)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left + wobble(0.02), y: bottom))
        path.addCurve(to: CGPoint(x: left + width, y: bottom + tilt),
                      control1: CGPoint(x: left + width * 0.3, y: bottom + wobble(0.03)),
                      control2: CGPoint(x: left + width * 0.7, y: bottom + tilt + wobble(0.03)))
        path.addQuadCurve(to: CGPoint(x: left + width - fontSize * 0.03, y: top + tilt),
                          control: CGPoint(x: left + width + fontSize * 0.08, y: (top + bottom) / 2))
        path.addCurve(to: CGPoint(x: left + fontSize * 0.02, y: top),
                      control1: CGPoint(x: left + width * 0.7, y: top + tilt + wobble(0.03)),
                      control2: CGPoint(x: left + width * 0.3, y: top + wobble(0.03)))
        path.addQuadCurve(to: CGPoint(x: left, y: bottom), control: CGPoint(x: left - fontSize * 0.06, y: (top + bottom) / 2))
        path.closeSubpath()
        context.setFillColor(color)
        context.addPath(path)
        context.fillPath()
    }
}

/// Deterministic noise: a stroke looks the same in every frame and in the export.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed | 1 }

    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 33) / Double(UInt64(1) << 31)
    }
}
