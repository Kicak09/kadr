import Foundation

/// New colours for the single colours of a drawing. Shades and soft edges move along with the colour they belong to.
struct ElementColors: Codable, Sendable, Equatable {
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
    func matching(_ film: [RGBAColor], turn: Int, keepsSkin: Bool) -> ElementColors {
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
            result.to[index] = FilmPalette.color(.init(l: tone.l * 0.8 + target.l * 0.2, a: target.a * scale, b: target.b * scale))
        }
        return result
    }

    static func isSkin(_ tone: FilmPalette.Lab) -> Bool {
        let hue = atan2(tone.b, tone.a)
        return tone.l > 0.4 && tone.l < 0.95 && tone.chroma > 0.025 && tone.chroma < 0.16 && hue > 0.3 && hue < 1.45
    }

    /// Letters that can still be read on the ground, otherwise black or white
    static func letters(_ color: RGBAColor, on ground: RGBAColor) -> RGBAColor {
        FilmPalette.contrast(FilmPalette.luminance(color), FilmPalette.luminance(ground)) < 3.5 ? FilmPalette.ink(on: ground) : color
    }
}
