import Foundation

extension ClipColor {
    static func matching(_ own: LookStatistics, to model: LookStatistics, adjusted: ClipColor) -> ClipColor {
        func limited(_ value: Double, _ limit: Double) -> Double { min(max(value, -limit), limit) }
        var color = ClipColor()
        color.exposure = limited(log2(max(model.medianLuma, 0.004) / max(own.medianLuma, 0.004)) + adjusted.exposure, 1.5)
        // The shader moves red against blue by 1.25 stops per unit, and green against both by 0.53.
        color.temperature = limited((model.warmth - own.warmth) / 1.25 + adjusted.temperature, 0.8)
        color.tint = limited((own.greenness - model.greenness) / 0.53 + adjusted.tint, 0.6)
        color.saturation = min(max(model.saturation(temperature: adjusted.temperature, tint: adjusted.tint) / max(own.saturation(temperature: color.temperature, tint: color.tint), 0.05), 0.7), 1.4) * adjusted.saturation
        color.contrast = adjusted.contrast
        color.shadows = adjusted.shadows
        color.highlights = adjusted.highlights
        return color
    }
}
