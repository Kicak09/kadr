import Foundation

/// Finds the colours of a film and picks the ones that stay readable on it.
enum FilmPalette {
    /// Lightness and two colour axes that match the eye (OKLab).
    struct Lab: Sendable, Equatable {
        var l: Double, a: Double, b: Double
        var chroma: Double { (a * a + b * b).squareRoot() }
        func distance(_ o: Lab) -> Double { ((l - o.l) * (l - o.l) * 0.5 + (a - o.a) * (a - o.a) * 4 + (b - o.b) * (b - o.b) * 4).squareRoot() }
    }

    /// Up to six colours, the most telling first.
    /// - Parameter pixels: linear light, from several moments
    static func colors(in pixels: [SIMD3<Float>]) -> [RGBAColor] {
        let step = max(1, pixels.count / 6000)
        let samples = stride(from: 0, to: pixels.count, by: step).map { lab(linear: SIMD3<Double>(pixels[$0])) }
        guard samples.count >= 8 else { return [] }
        let (centers, counts) = groups(of: samples)
        func score(_ index: Int) -> Double { (Double(counts[index]) / Double(samples.count)).squareRoot() * (0.03 + centers[index].chroma) }
        var chosen: [Lab] = []
        for index in centers.indices.sorted(by: { score($0) > score($1) }) where Double(counts[index]) > 0.004 * Double(samples.count) {
            if chosen.count < 6, chosen.allSatisfy({ $0.distance(centers[index]) > 0.07 }) { chosen.append(centers[index]) }
        }
        return chosen.map(color)
    }

    /// Colours that belong together, with their number of samples
    static func groups(of samples: [Lab]) -> (centers: [Lab], counts: [Int]) {
        // Farthest point seeding finds small but strong colours, and always the same ones.
        var centers = [mean(samples)]
        while centers.count < 9, let next = samples.max(by: { nearest($0, centers).distance < nearest($1, centers).distance }), nearest(next, centers).distance > 0.05 { centers.append(next) }
        var counts = [Int](repeating: 0, count: centers.count)
        for _ in 0..<10 {
            var sums = [Lab](repeating: Lab(l: 0, a: 0, b: 0), count: centers.count)
            counts = [Int](repeating: 0, count: centers.count)
            for sample in samples {
                let index = nearest(sample, centers).index
                sums[index].l += sample.l; sums[index].a += sample.a; sums[index].b += sample.b
                counts[index] += 1
            }
            for index in centers.indices where counts[index] > 0 {
                let n = Double(counts[index])
                centers[index] = Lab(l: sums[index].l / n, a: sums[index].a / n, b: sums[index].b / n)
            }
        }
        return (centers, counts)
    }

    /// The strongest colour of the film, moved so far towards light or dark that it stands out from the background.
    /// - Parameter background: linear brightness behind the element, 0...1
    static func accent(from colors: [RGBAColor], on background: Double, index: Int = 0) -> RGBAColor {
        let vivid = colors.filter { lab($0).chroma > 0.035 }
        guard !vivid.isEmpty else { return background > 0.35 ? RGBAColor(hex: 0x1A1A1A) : .white }
        var tone = lab(vivid[index % vivid.count])
        // Muted film colours look dirty as a flat shape.
        let boost = max(1, 0.11 / tone.chroma)
        tone.a *= boost; tone.b *= boost
        let direction = background > 0.35 ? -0.02 : 0.02
        var best = color(tone)
        for _ in 0..<45 where contrast(luminance(best), background) < 3.2 {
            tone.l = min(max(tone.l + direction, 0.12), 0.96)
            best = color(tone)
        }
        return best
    }

    /// Whether a text gets lost on what lies behind it. The brightest part counts for light letters, the darkest one for dark letters.
    static func isLost(_ text: RGBAColor, on pixels: [SIMD3<Float>]) -> Bool {
        guard pixels.count >= 8 else { return false }
        let levels = pixels.map { Double($0.x) * 0.2126 + Double($0.y) * 0.7152 + Double($0.z) * 0.0722 }.sorted()
        let own = luminance(text)
        return min(contrast(own, levels[levels.count * 92 / 100]), contrast(own, levels[levels.count * 8 / 100])) < 2.6
    }

    /// Black or white, whichever can be read on the colour.
    static func ink(on color: RGBAColor) -> RGBAColor {
        contrast(luminance(color), 0.005) > contrast(luminance(color), 0.93) ? RGBAColor(hex: 0x111111) : .white
    }

    /// The same colour much darker, for the label below another one
    static func deep(_ c: RGBAColor) -> RGBAColor {
        var tone = lab(c)
        (tone.a, tone.b) = (tone.a * 0.45, tone.b * 0.45)
        tone.l = tone.l > 0.45 ? 0.24 : 0.9
        return color(tone)
    }

    /// The same colour close to white (or to black for a dark one), for smaller letters
    static func pale(_ c: RGBAColor) -> RGBAColor {
        var tone = lab(c)
        (tone.a, tone.b) = (tone.a * 0.4, tone.b * 0.4)
        tone.l = tone.l > 0.5 ? max(tone.l, 0.93) : min(tone.l, 0.22)
        return color(tone)
    }

    static func luminance(_ c: RGBAColor) -> Double { 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue) }
    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    // MARK: Conversion

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func display(_ v: Double) -> Double { let v = min(max(v, 0), 1); return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }

    static func lab(_ c: RGBAColor) -> Lab { lab(linear: SIMD3(linear(c.red), linear(c.green), linear(c.blue))) }

    private static func lab(linear c: SIMD3<Double>) -> Lab {
        let l = cbrt(0.4122214708 * c.x + 0.5363325363 * c.y + 0.0514459929 * c.z)
        let m = cbrt(0.2119034982 * c.x + 0.6806995451 * c.y + 0.1073969566 * c.z)
        let s = cbrt(0.0883024619 * c.x + 0.2817188376 * c.y + 0.6299787005 * c.z)
        return Lab(l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                   a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                   b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    static func color(_ c: Lab) -> RGBAColor {
        let l = pow(c.l + 0.3963377774 * c.a + 0.2158037573 * c.b, 3)
        let m = pow(c.l - 0.1055613458 * c.a - 0.0638541728 * c.b, 3)
        let s = pow(c.l - 0.0894841775 * c.a - 1.2914855480 * c.b, 3)
        return RGBAColor(red: display(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                         green: display(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                         blue: display(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }

    private static func mean(_ all: [Lab]) -> Lab {
        let n = Double(all.count)
        return Lab(l: all.reduce(0) { $0 + $1.l } / n, a: all.reduce(0) { $0 + $1.a } / n, b: all.reduce(0) { $0 + $1.b } / n)
    }

    private static func nearest(_ sample: Lab, _ centers: [Lab]) -> (index: Int, distance: Double) {
        var best = (index: 0, distance: Double.infinity)
        for (index, center) in centers.enumerated() {
            let distance = center.distance(sample)
            if distance < best.distance { best = (index, distance) }
        }
        return best
    }
}
