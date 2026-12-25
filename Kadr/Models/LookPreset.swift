import Foundation

/// Every colour and film parameter of the Metal pipeline. Neutral values leave the image untouched.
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

    static let neutral = LookParameters()

    /// Interpolates every numeric parameter from neutral (0) to this look (1).
    func scaled(_ amount: Double) -> LookParameters {
        LookParameters.neutral.mixed(with: self, amount: amount)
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
            lutFileName: other.lutFileName ?? lutFileName, lutMix: lerp(\.lutMix))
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
            LookParameters(temperature: 0.12, highlights: -0.14, shadows: 0.06, contrast: 1.06,
                           saturation: 0.95, vignette: 0.14, halation: 0.06, bloom: 0.10, grain: 0.08,
                           acesMix: 0.12, highlightWarmth: 0.08)
        case .goldenCottage:
            LookParameters(exposureEV: 0.08, temperature: 0.24, tint: 0.03, highlights: -0.20,
                           shadows: 0.14, contrast: 0.98, saturation: 1.02, vignette: 0.18,
                           halation: 0.20, bloom: 0.32, grain: 0.16, acesMix: 0.20,
                           shadowWarmth: 0.10, highlightWarmth: 0.22)
        case .analogDesk:
            LookParameters(temperature: 0.02, highlights: -0.12, shadows: -0.04, contrast: 1.12,
                           saturation: 0.86, vignette: 0.16, halation: 0.10, bloom: 0.08, grain: 0.12,
                           acesMix: 0.22, shadowWarmth: -0.20, highlightWarmth: 0.18)
        case .warmMinimal:
            LookParameters(temperature: 0.10, highlights: -0.10, shadows: 0.16, contrast: 1.03,
                           saturation: 1.0, vignette: 0.06, bloom: 0.08, grain: 0.05,
                           highlightWarmth: 0.06)
        case .nostalgia35:
            LookParameters(exposureEV: 0.06, temperature: 0.20, tint: 0.05, highlights: -0.18,
                           shadows: 0.12, contrast: 1.08, saturation: 1.10, vignette: 0.22,
                           halation: 0.42, bloom: 0.20, grain: 0.34, grainChroma: 0.35, acesMix: 0.30,
                           shadowWarmth: 0.20, highlightWarmth: 0.16)
        case .noir:
            LookParameters(highlights: -0.06, shadows: -0.18, contrast: 1.34, saturation: 0.0,
                           vignette: 0.32, halation: 0.0, bloom: 0.10, grain: 0.24, grainChroma: 0,
                           acesMix: 0.35)
        case .morning:
            LookParameters(exposureEV: 0.18, temperature: 0.04, highlights: -0.10, shadows: 0.22,
                           contrast: 0.97, saturation: 1.08, bloom: 0.14, grain: 0.03,
                           highlightWarmth: 0.05)
        case .nightLamp:
            LookParameters(exposureEV: -0.06, temperature: 0.16, highlights: -0.24, shadows: -0.10,
                           contrast: 1.10, saturation: 0.92, vignette: 0.34, halation: 0.24,
                           bloom: 0.24, grain: 0.20, acesMix: 0.28, shadowWarmth: -0.06,
                           highlightWarmth: 0.26)
        }
    }
}
