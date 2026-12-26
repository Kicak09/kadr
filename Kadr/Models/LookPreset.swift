import Foundation

/// One colour wheel: a point inside the unit circle (y up) that pushes the tones towards a hue, and a brightness.
struct ColorWheel: Codable, Sendable, Equatable {
    var x = 0.0
    var y = 0.0
    /// -1...1
    var level = 0.0

    var isNeutral: Bool { self == ColorWheel() }

    /// Push per channel. Red lies at 0 degrees, green at 120, blue at 240; the sum is zero, so only the hue moves.
    var rgb: SIMD3<Double> {
        let side = 3.0.squareRoot() / 2
        return SIMD3(x, -x / 2 + y * side, -x / 2 - y * side)
    }

    /// Same direction, never outside of the circle.
    func moved(toX x: Double, y: Double) -> ColorWheel {
        let length = max(1, (x * x + y * y).squareRoot())
        return ColorWheel(x: x / length, y: y / length, level: level)
    }

    func mixed(with other: ColorWheel, _ t: Double) -> ColorWheel {
        ColorWheel(x: x + (other.x - x) * t, y: y + (other.y - y) * t, level: level + (other.level - level) * t)
    }
}

extension KeyedDecodingContainer {
    /// Projects and presets saved before the wheels existed stay readable.
    func decode(_ type: ColorWheel.Type, forKey key: Key) throws -> ColorWheel {
        try decodeIfPresent(type, forKey: key) ?? ColorWheel()
    }
}

/// Every colour and film parameter of the Metal pipeline. Neutral values leave the image untouched.
/// One range of colour, changed without touching the others: wood, skin, plants, sky
struct HueShift: Codable, Sendable, Equatable {
    /// Red, orange, yellow, green, turquoise, blue, violet, pink: middle of each range in degrees
    static let centers: [Double] = [0, 30, 60, 120, 180, 220, 275, 320]

    /// -1...1, towards the neighbours
    var hue = 0.0
    var saturation = 0.0
    var brightness = 0.0

    var isNeutral: Bool { hue == 0 && saturation == 0 && brightness == 0 }

    static func mixed(_ a: [HueShift]?, _ b: [HueShift]?, _ t: Double) -> [HueShift]? {
        guard a != nil || b != nil else { return nil }
        let none = [HueShift](repeating: HueShift(), count: centers.count)
        func between(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
        let pairs = zip(a ?? none, b ?? none)
        let result: [HueShift] = pairs.map { x, y in
            HueShift(hue: between(x.hue, y.hue), saturation: between(x.saturation, y.saturation), brightness: between(x.brightness, y.brightness))
        }
        return result.allSatisfy { $0.isNeutral } ? nil : result
    }
}

struct LookParameters: Codable, Sendable, Equatable {
    /// Stops, applied in linear light as `pow(2, ev)`.
    var exposureEV: Double = 0
    /// -1 (cool) ... 1 (warm)
    var temperature: Double = 0
    /// -1 (green) ... 1 (magenta)
    var tint: Double = 0
    var highlights: Double = 0
    var shadows: Double = 0
    /// 1 = neutral, pivots around 0.18 grey
    var contrast: Double = 1
    var saturation: Double = 1
    var vignette: Double = 0
    var halation: Double = 0
    var bloom: Double = 0
    var grain: Double = 0
    /// Share of colour noise in the grain, 0 = monochrome
    var grainChroma: Double = 0.15
    /// Blend of the ACES filmic curve
    var acesMix: Double = 0
    /// Split toning: signed warmth added to shadows and highlights
    var shadowWarmth: Double = 0
    var highlightWarmth: Double = 0
    var lutFileName: String?
    var lutMix: Double = 1
    var shadowWheel = ColorWheel()
    var midtoneWheel = ColorWheel()
    var highlightWheel = ColorWheel()
    /// Eight ranges of colour, each one by itself; `nil` = untouched
    var hues: [HueShift]?

    static let neutral = LookParameters()

    /// Interpolates every numeric parameter from neutral (0) to this look (1).
    func scaled(_ amount: Double) -> LookParameters {
        var result = LookParameters.neutral.mixed(with: self, amount: amount)
        // The table fades from nothing, not from its own full strength.
        if lutFileName != nil { result.lutMix = lutMix * min(max(amount, 0), 1) }
        return result
    }

    func mixed(with other: LookParameters, amount: Double) -> LookParameters {
        let t = min(max(amount, 0), 1)
        func lerp(_ key: KeyPath<LookParameters, Double>) -> Double {
            self[keyPath: key] + (other[keyPath: key] - self[keyPath: key]) * t
        }
        return LookParameters(
            exposureEV: lerp(\.exposureEV), temperature: lerp(\.temperature), tint: lerp(\.tint),
            highlights: lerp(\.highlights), shadows: lerp(\.shadows), contrast: lerp(\.contrast),
            saturation: lerp(\.saturation), vignette: lerp(\.vignette), halation: lerp(\.halation),
            bloom: lerp(\.bloom), grain: lerp(\.grain), grainChroma: lerp(\.grainChroma),
            acesMix: lerp(\.acesMix), shadowWarmth: lerp(\.shadowWarmth),
            highlightWarmth: lerp(\.highlightWarmth),
            lutFileName: other.lutFileName ?? lutFileName, lutMix: lerp(\.lutMix),
            shadowWheel: shadowWheel.mixed(with: other.shadowWheel, t),
            midtoneWheel: midtoneWheel.mixed(with: other.midtoneWheel, t),
            highlightWheel: highlightWheel.mixed(with: other.highlightWheel, t), hues: HueShift.mixed(hues, other.hues, t))
    }
}

/// Named looks. Each editing recipe owns one, and Auto-Look picks among them.
enum LookPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case cleanWarm, essayWarm, goldenCottage, analogDesk, warmMinimal
    case nostalgia35, noir, morning, nightLamp

    var id: String { rawValue }

    var parameters: LookParameters {
        switch self {
        case .cleanWarm:
            LookParameters(temperature: 0.06, highlights: -0.08, shadows: 0.10, contrast: 1.05,
                           saturation: 1.05, bloom: 0.04, grain: 0.03)
        case .essayWarm:
            LookParameters(exposureEV: -0.14, temperature: 0.10, highlights: -0.20, shadows: -0.06, contrast: 1.20,
                           saturation: 0.76, vignette: 0.26, halation: 0.06, bloom: 0.08, grain: 0.08,
                           acesMix: 0.20, shadowWarmth: -0.26, highlightWarmth: 0.22)
        case .goldenCottage:
            LookParameters(exposureEV: 0.12, temperature: 0.26, tint: 0.02, highlights: -0.24,
                           shadows: 0.22, contrast: 0.92, saturation: 1.0, vignette: 0.18,
                           halation: 0.14, bloom: 0.38, grain: 0.10, acesMix: 0.12,
                           shadowWarmth: 0.16, highlightWarmth: 0.20)
        case .analogDesk:
            LookParameters(exposureEV: 0.02, temperature: -0.04, tint: -0.14, highlights: -0.24, shadows: 0.26, contrast: 0.90,
                           saturation: 0.72, vignette: 0.10, halation: 0.12, bloom: 0.08, grain: 0.22,
                           acesMix: 0.10, shadowWarmth: -0.24, highlightWarmth: 0.26)
        case .warmMinimal:
            LookParameters(exposureEV: 0.22, temperature: 0.05, highlights: -0.10, shadows: 0.34, contrast: 0.84,
                           saturation: 0.60, bloom: 0.06, grain: 0.05,
                           shadowWarmth: 0.12, highlightWarmth: 0.04)
        case .nostalgia35:
            LookParameters(exposureEV: 0.04, temperature: 0.03, tint: -0.07, highlights: -0.16,
                           shadows: 0.04, contrast: 1.20, saturation: 1.12, vignette: 0.12,
                           halation: 0.42, bloom: 0.20, grain: 0.34, grainChroma: 0.35, acesMix: 0.30,
                           shadowWarmth: -0.16, highlightWarmth: 0.18)
        case .noir:
            LookParameters(highlights: -0.06, shadows: -0.18, contrast: 1.34, saturation: 0.0,
                           vignette: 0.32, halation: 0.0, bloom: 0.10, grain: 0.24, grainChroma: 0,
                           acesMix: 0.35)
        case .morning:
            LookParameters(exposureEV: 0.20, temperature: -0.20, tint: 0.03, highlights: -0.06, shadows: 0.12,
                           contrast: 1.08, saturation: 1.18, bloom: 0.14, grain: 0.03,
                           shadowWarmth: -0.08, highlightWarmth: 0.10)
        case .nightLamp:
            LookParameters(exposureEV: -0.22, temperature: -0.04, highlights: -0.26, shadows: -0.20,
                           contrast: 1.16, saturation: 0.84, vignette: 0.42, halation: 0.24,
                           bloom: 0.24, grain: 0.20, acesMix: 0.28, shadowWarmth: -0.34,
                           highlightWarmth: 0.34)
        }
    }
}
