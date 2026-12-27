import Foundation

/// New colours for the single colours of a drawing. Shades and soft edges move along with the colour they belong to.
struct ElementColors: Codable, Sendable, Hashable {
    /// The main colours as drawn, the most widespread first
    var from: [RGBAColor]
    /// What they become
    var to: [RGBAColor]

    static let limit = 8

    init(_ colors: [RGBAColor]) { (from, to) = (Array(colors.prefix(Self.limit)), Array(colors.prefix(Self.limit))) }

    var isPlain: Bool { from == to }

    /// How far a colour reaches; the same numbers as in `MatteAndOverlay.metal`
    static let reach = 0.1, floor = 0.002

    struct Shift: Sendable {
        var from: FilmPalette.Lab, by: FilmPalette.Lab
    }

    var shifts: [Shift] {
        zip(from, to).map { from, to in
            let (a, b) = (FilmPalette.lab(from), FilmPalette.lab(to))
            return Shift(from: a, by: .init(l: b.l - a.l, a: b.a - a.a, b: b.b - a.b))
        }
    }

    static func apply(_ shifts: [Shift], to tone: FilmPalette.Lab) -> FilmPalette.Lab {
        var (sum, by) = (floor, FilmPalette.Lab(l: 0, a: 0, b: 0))
        for shift in shifts {
            let distance = tone.distance(shift.from)
            let weight = exp(-distance * distance / (2 * reach * reach))
            sum += weight
            (by.l, by.a, by.b) = (by.l + weight * shift.by.l, by.a + weight * shift.by.a, by.b + weight * shift.by.b)
        }
        return .init(l: min(max(tone.l + by.l / sum, 0), 1), a: tone.a + by.a / sum, b: tone.b + by.b / sum)
    }

    // MARK: Finding

    /// The main colours of a drawing, the most widespread first
    /// - Parameter pixels: opaque ones, display values
    static func main(of pixels: [RGBAColor]) -> [RGBAColor] {
        let samples = stride(from: 0, to: pixels.count, by: max(1, pixels.count / 5000)).map { FilmPalette.lab(pixels[$0]) }
        guard samples.count >= 8 else { return [] }
        let (centers, counts) = FilmPalette.groups(of: samples)
        var chosen: [FilmPalette.Lab] = []
        for index in centers.indices.sorted(by: { counts[$0] > counts[$1] }) {
            // Something dark on a white card, or the other way round, is a thin line and not the edge of a shade.
            let isLine = chosen.first.map { abs($0.l - centers[index].l) > 0.45 } ?? false
            let least = centers[index].chroma > 0.05 ? 0.0015 : isLine ? 0.004 : 0.012
            guard Double(counts[index]) > least * Double(samples.count) else { continue }
            if chosen.count < limit, chosen.allSatisfy({ $0.distance(centers[index]) > 0.12 }) { chosen.append(centers[index]) }
        }
        return chosen.map(FilmPalette.color)
    }

    // MARK: Colours of the film

    /// The drawing in the colours of the film: what is light stays light, what is grey stays grey, shades of one colour stay shades of one colour.
    /// - Parameter turn: another arrangement of the same colours
    /// - Parameter keepsSkin: drawings of people
    /// - Parameter isCard: words are written on it, so its ground stays paper or night whatever colours the film has
    func matching(_ film: [RGBAColor], turn: Int, keepsSkin: Bool, isCard: Bool = false) -> ElementColors {
        let tones = film.map(FilmPalette.lab)
        // Even a grey film has a slight hue.
        let vivid = tones.filter { $0.chroma > 0.035 }
        let hues = vivid.isEmpty ? Array(tones.sorted { $0.chroma > $1.chroma }.prefix(1)) : vivid
        guard !hues.isEmpty else { return self }
        var result = self
        let own = from.map(FilmPalette.lab)
        let isColoured = own.contains { $0.chroma > 0.05 && !(keepsSkin && Self.isSkin($0)) }
        var families: [(hue: Double, target: FilmPalette.Lab)] = []
        for (index, tone) in own.enumerated() {
            result.to[index] = from[index]
            if keepsSkin, Self.isSkin(tone) { continue }
            // A light card stays light and a dark one dark; only lines and arrows get the strong colours.
            if index == 0, isCard || (tone.l < 0.35 && tone.chroma <= 0.05), let ground = Self.ground(tone, hues[turn % hues.count]) {
                result.to[index] = FilmPalette.color(ground)
                continue
            }
            // Grey lines and shades of a card belong to its paper.
            if isCard, tone.chroma <= 0.05 { continue }
            guard tone.chroma > 0.05 || (!isColoured && index == 0) else { continue }
            let hue = atan2(tone.b, tone.a)
            let target: FilmPalette.Lab
            if let known = families.first(where: { abs(remainder($0.hue - hue, 2 * .pi)) < 0.45 }) { target = known.target } else {
                target = hues[(families.count + turn) % hues.count]
                families.append((hue, target))
            }
            // White and grey only get a breath of colour.
            // A white card stays a white card. A large ground is quieter than its details.
            let strength = tone.chroma <= 0.05 ? (tone.l > 0.9 ? 0.012 : 0.035) : min(max(tone.chroma * 0.5 + target.chroma * 0.6, 0.06), vivid.isEmpty ? 0.03 : index == 0 && isColoured ? 0.12 : 0.17)
            let scale = strength / max(target.chroma, 0.001)
            var light = tone.l * 0.8 + target.l * 0.2
            // On a middle tone neither black nor white letters can be read well.
            if isCard, index == 0, light > 0.44, light < 0.74 { light = light > 0.58 ? 0.74 : 0.44 }
            result.to[index] = FilmPalette.color(.init(l: light, a: target.a * scale, b: target.b * scale))
        }
        return result
    }

    /// What a neutral ground becomes: warm paper, or a night in the hue of the film. A coloured note is not neutral.
    private static func ground(_ tone: FilmPalette.Lab, _ film: FilmPalette.Lab) -> FilmPalette.Lab? {
        guard tone.chroma <= 0.05, tone.l > 0.8 || tone.l < 0.45 else { return nil }
        if tone.l > 0.8 {
            // Cold paper looks grey beside skin and wood, so only warm films lend it their hue.
            let isWarm = film.b > 0.02 && film.a > -0.02
            let scale = 0.013 / max(film.chroma, 0.001)
            return .init(l: min(max(tone.l, 0.955), 0.98), a: isWarm ? film.a * scale : 0.002, b: isWarm ? film.b * scale : 0.012)
        }
        let scale = min(0.03, film.chroma) / max(film.chroma, 0.001)
        return .init(l: min(tone.l, 0.27), a: film.a * scale, b: film.b * scale)
    }

    static func isSkin(_ tone: FilmPalette.Lab) -> Bool {
        let hue = atan2(tone.b, tone.a)
        return tone.l > 0.4 && tone.l < 0.95 && tone.chroma > 0.025 && tone.chroma < 0.16 && hue > 0.3 && hue < 1.45
    }

    /// Letters on a card, moved only as far towards black or white as reading takes: a grey second line stays quieter than the first.
    static func written(_ color: RGBAColor, on ground: RGBAColor, contrast least: Double = 7) -> RGBAColor {
        let (ink, back) = (FilmPalette.ink(on: ground), FilmPalette.luminance(ground))
        var (tone, best) = (FilmPalette.lab(color), color)
        let step = FilmPalette.luminance(ink) > back ? 0.01 : -0.01
        for _ in 0..<100 where FilmPalette.contrast(FilmPalette.luminance(best), back) < least {
            tone.l = min(max(tone.l + step, 0), 1)
            (tone.a, tone.b) = (tone.a * 0.98, tone.b * 0.98)
            best = FilmPalette.color(tone)
        }
        return FilmPalette.contrast(FilmPalette.luminance(best), back) < least ? ink : best
    }
}
