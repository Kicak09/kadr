import Foundation
#if canImport(AVFoundation)
import AVFoundation
import CoreGraphics
#endif

/// Colour statistics of one or more frames, measured in linear light (Rec.709).
struct LookStatistics: Sendable, Equatable {
    var medianLuma: Double
    var p5: Double
    var p95: Double
    /// Share of pixels with luma > 0.92
    var clippedHighlights: Double
    /// Share of pixels with luma < 0.08
    var deepShadows: Double
    /// Mean of (max - min) / max
    var meanSaturation: Double
    /// log2(R / B) of the neutral pixels: > 0 warm, < 0 cool
    var warmth: Double
    /// log2(G / sqrt(R * B)) of the neutral pixels: > 0 green, < 0 magenta
    var greenness: Double

    /// Some of the pixels, to see what a correction would make of them
    private var sample: [SIMD3<Float>] = []

    /// Mean saturation after a white balance, with the gains of the renderer. A cast is not colour.
    func saturation(temperature: Double, tint: Double) -> Double {
        guard !sample.isEmpty else { return meanSaturation }
        let gain = SIMD3<Float>(Float(exp2(0.55 * temperature + 0.18 * tint)), Float(exp2(-0.35 * tint)), Float(exp2(-0.70 * temperature + 0.18 * tint)))
        return sample.reduce(0.0) { sum, pixel in
            let new = pixel * gain
            let high = max(new.x, new.y, new.z)
            return sum + (high > 0.001 ? Double((high - min(new.x, new.y, new.z)) / high) : 0)
        } / Double(sample.count)
    }

    var contrastRange: Double { p95 - p5 }
    /// Judged by ratio, because a dark scene always has a small range in linear light.
    var isFlat: Bool { p95 < (p5 + 0.01) * 4 }

    /// - Parameter pixels: linear RGB triples
    init?(linearPixels pixels: [SIMD3<Float>]) {
        guard !pixels.isEmpty else { return nil }
        var lumas = pixels.map { 0.2126 * $0.x + 0.7152 * $0.y + 0.0722 * $0.z }
        var saturation = 0.0
        var clipped = 0
        var dark = 0
        var neutral = SIMD3<Double>(0, 0, 0)
        var neutralWeight = 0.0
        for (pixel, luma) in zip(pixels, lumas) {
            let high = max(pixel.x, pixel.y, pixel.z)
            let low = min(pixel.x, pixel.y, pixel.z)
            let chroma = high > 0.001 ? Double((high - low) / high) : 0
            saturation += chroma
            if luma > 0.92 { clipped += 1 }
            if luma < 0.08 { dark += 1 }
            // Grey-world on mid-tones, where weakly coloured pixels tell the most about the light.
            if luma > 0.02, luma < 0.9 {
                let weight = pow(max(0, 1 - chroma), 2) + 0.02
                neutral += SIMD3(Double(pixel.x), Double(pixel.y), Double(pixel.z)) / Double(luma) * weight
                neutralWeight += weight
            }
        }
        sample = stride(from: 0, to: pixels.count, by: max(1, pixels.count / 1500)).map { pixels[$0] }
        lumas.sort()
        func quantile(_ q: Double) -> Double { Double(lumas[Int(q * Double(lumas.count - 1))]) }
        medianLuma = quantile(0.5)
        p5 = quantile(0.05)
        p95 = quantile(0.95)
        clippedHighlights = Double(clipped) / Double(pixels.count)
        deepShadows = Double(dark) / Double(pixels.count)
        meanSaturation = saturation / Double(pixels.count)
        if neutralWeight > 0 {
            let r = max(neutral.x / neutralWeight, 1e-3)
            let g = max(neutral.y / neutralWeight, 1e-3)
            let b = max(neutral.z / neutralWeight, 1e-3)
            warmth = log2(r / b)
            greenness = log2(g / (r * b).squareRoot())
        } else {
            warmth = 0
            greenness = 0
        }
    }
}

struct AutoLookProposal: Sendable, Equatable {
    var statistics: LookStatistics
    var recipeID: String
    /// Creative look of the recipe plus the technical corrections for this footage.
    var look: LookParameters
    /// Readable description in the language of the interface.
    var report: String
}

/// Turns measurements into a report, a recipe and safe corrections.
enum LookAdvisor {
    static func propose(statistics s: LookStatistics, colorFormat: SourceColorFormat, isCinematic: Bool = false) -> AutoLookProposal {
        // Exposure: move the median towards 0.18, but only part of the way, so night stays night.
        let wantedEV = log2(0.18 / max(s.medianLuma, 0.004))
        let isNight = s.medianLuma < 0.045 && s.deepShadows > 0.55
        var exposure = min(max(wantedEV * (isNight ? 0.22 : 0.5), -0.9), 0.9)
        // Never push highlights that are already at the limit.
        if s.clippedHighlights > 0.02 { exposure = min(exposure, 0.15) }

        // White balance: remove about half of the cast and keep some warmth of evening light.
        let temperature = min(max(-(s.warmth - 0.08) * (s.warmth > 0.08 ? 0.45 : 0.65), -0.35), 0.35)
        let tint = min(max(s.greenness * 1.1, -0.25), 0.25)

        let recipe = recipe(for: s, isNight: isNight)
        let creative = (EditingRecipePreset.builtIn.first { $0.id == recipe } ?? .igMinimal).look
        var look = creative
        look.exposureEV = min(max(creative.exposureEV + exposure, -1), 1)
        look.temperature = min(max(creative.temperature * 0.7 + temperature, -0.5), 0.5)
        look.tint = min(max(creative.tint + tint, -0.3), 0.3)
        look.highlights = min(max(creative.highlights - min(s.clippedHighlights * 4, 0.35), -0.7), 0.3)
        look.shadows = min(max(creative.shadows + (isNight ? 0 : min(max(s.deepShadows - 0.30, 0) * 0.5, 0.25)), -0.3), 0.5)
        let contrastFix = s.isFlat ? 0.10 : s.contrastRange > 0.75 ? -0.06 : 0
        look.contrast = min(max(creative.contrast + contrastFix, 0.85), 1.4)
        if creative.saturation > 0 {
            let saturationFix = s.meanSaturation < 0.18 ? 0.08 : s.meanSaturation > 0.55 ? -0.10 : 0
            look.saturation = min(max(creative.saturation + saturationFix, 0.7), 1.25)
        }
        // Clipped areas already glow: less bloom and halation keeps detail around them.
        let glow = 1 - min(s.clippedHighlights * 5, 0.5)
        look.bloom = creative.bloom * glow
        look.halation = creative.halation * glow
        // Dark 8-bit footage brings its own noise.
        look.grain = creative.grain * (s.medianLuma < 0.06 && colorFormat == .sdr ? 0.6 : 1)

        return AutoLookProposal(statistics: s, recipeID: recipe, look: look,
                                report: report(s, isNight: isNight, colorFormat: colorFormat, isCinematic: isCinematic))
    }

    private static func recipe(for s: LookStatistics, isNight: Bool) -> String {
        if isNight { return "nightDiary" }
        if s.meanSaturation < 0.07 { return "noirDocumentary" }
        if s.warmth > 0.75 { return s.contrastRange > 0.5 ? "nostalgia35" : "cinematicEssay" }
        if s.warmth > 0.35 { return "essay" }
        if s.medianLuma > 0.26 { return "morningVlog" }
        if s.warmth < -0.35 || s.contrastRange > 0.65 { return "deskCraft" }
        if s.medianLuma < 0.12 { return "essay" }
        return s.contrastRange < 0.35 ? "productivity" : "igMinimal"
    }

    private static func report(_ s: LookStatistics, isNight: Bool, colorFormat: SourceColorFormat, isCinematic: Bool) -> String {
        var parts: [String] = []
        switch s.medianLuma {
        case _ where isNight: parts.append(L.AutoLook.night)
        case ..<0.05: parts.append(L.AutoLook.dark)
        case ..<0.12: parts.append(L.AutoLook.slightlyDark)
        case ..<0.30: parts.append(L.AutoLook.wellExposed)
        default: parts.append(L.AutoLook.bright)
        }
        if s.greenness > 0.10 { parts.append(L.AutoLook.greenCast) }
        else if s.greenness < -0.14 { parts.append(L.AutoLook.magentaCast) }
        switch s.warmth {
        case ..<(-0.25): parts.append(L.AutoLook.coolLight)
        case 0.75...: parts.append(L.AutoLook.veryWarmLight)
        case 0.35...: parts.append(L.AutoLook.warmLight)
        default: parts.append(L.AutoLook.neutralLight)
        }
        if s.clippedHighlights > 0.02 { parts.append(L.AutoLook.clipped(Int((s.clippedHighlights * 100).rounded()))) }
        if s.isFlat, !isNight { parts.append(L.AutoLook.flat) }
        if s.contrastRange > 0.75 { parts.append(L.AutoLook.harsh) }
        parts.append(colorFormat == .sdr ? L.AutoLook.sdr : colorFormat == .hlg ? L.AutoLook.dolbyVision : L.AutoLook.pq)
        if isCinematic { parts.append(L.AutoLook.cinematic) }
        return parts.joined(separator: ", ") + "."
    }
}

#if canImport(AVFoundation)
/// Samples six small frames of a clip and proposes a look.
struct AutoLookAnalyzer: Sendable {
    static let frameCount = 6
    static let maximumEdge: CGFloat = 384

    func analyze(url: URL, range: TimeSpan, colorFormat: SourceColorFormat, isCinematic: Bool, isLog: Bool = false) async throws -> AutoLookProposal {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: Self.maximumEdge, height: Self.maximumEdge)
        let tolerance = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var pixels: [SIMD3<Float>] = []
        for index in 0..<Self.frameCount {
            try Task.checkCancellation()
            let position = range.start + range.duration * (Double(index) + 0.5) / Double(Self.frameCount)
            guard let frame = try? await generator.image(at: CMTime(seconds: position, preferredTimescale: 600)).image else { continue }
            pixels += Self.linearPixels(of: isLog ? AppleLog.converted(frame) ?? frame : frame)
        }
        guard let statistics = LookStatistics(linearPixels: pixels) else { throw KadrError.cannotReadFrames }
        return LookAdvisor.propose(statistics: statistics, colorFormat: colorFormat, isCinematic: isCinematic)
    }

    /// Draws into extended linear sRGB. ColorSync converts HLG and P3, so all sources share one scale.
    static func linearPixels(of image: CGImage) -> [SIMD3<Float>] {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB) else { return [] }
        var buffer = [Float](repeating: 0, count: width * height * 4)
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue
        let drawn = buffer.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                                          bytesPerRow: width * 16, space: space, bitmapInfo: info) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: buffer.count, by: 8).map {  // every second pixel is plenty
            SIMD3(max(0, buffer[$0]), max(0, buffer[$0 + 1]), max(0, buffer[$0 + 2]))
        }
    }
}
#endif
