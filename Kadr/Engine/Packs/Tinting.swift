import CoreGraphics
import Foundation

/// The colour of an element for small pictures in lists: the same rule as in `MatteAndOverlay.metal`.
enum Tinting {
    /// The main tone becomes the colour; darker parts go to black, lighter ones to white.
    static func channel(_ light: Double, tone: Double, colour: Double) -> Double {
        light <= tone ? colour * (light / tone) : colour + (1 - colour) * (light - tone) / max(1 - tone, 0.01)
    }

    /// The opaque pixels, thinned out
    static func opaque(_ image: CGImage) -> [RGBAColor] {
        guard let data = RenderPipeline.pixels(of: image) else { return [] }
        let step = 4 * max(1, data.count / 36_000)
        var found: [RGBAColor] = []
        for index in stride(from: 0, to: data.count - 3, by: step) where data[index + 3] >= 200 {
            found.append(color(data, index))
        }
        return found
    }

    /// The colour of a pixel without its transparency
    private static func color(_ data: [UInt8], _ index: Int) -> RGBAColor {
        let alpha = Double(data[index + 3])
        func part(_ offset: Int) -> Double { min(1, Double(data[index + offset]) / alpha) }
        return RGBAColor(red: part(2), green: part(1), blue: part(0))
    }

    /// Every colour by itself
    static func apply(_ colors: ElementColors, to image: CGImage) -> CGImage? {
        guard var data = RenderPipeline.pixels(of: image) else { return nil }
        let shifts = colors.shifts
        // Flat drawings repeat few colours.
        var known: [Int: RGBAColor] = [:]
        for index in stride(from: 0, to: data.count - 3, by: 4) where data[index + 3] > 0 {
            let alpha = Double(data[index + 3])
            let own = color(data, index)
            let key = Int(own.red * 63) << 12 | Int(own.green * 63) << 6 | Int(own.blue * 63)
            let fresh: RGBAColor
            if let hit = known[key] { fresh = hit } else {
                fresh = FilmPalette.color(ElementColors.apply(shifts, to: FilmPalette.lab(own)))
                known[key] = fresh
            }
            data[index] = UInt8(fresh.blue * alpha)
            data[index + 1] = UInt8(fresh.green * alpha)
            data[index + 2] = UInt8(fresh.red * alpha)
        }
        return picture(data, like: image)
    }

    private static func picture(_ data: [UInt8], like image: CGImage) -> CGImage? {
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: image.width * 4, space: space, bitmapInfo: info,
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// - Parameter tone: main tone of the drawing at rest, so all pictures of a movement get the same colour
    static func apply(_ color: RGBAColor, to image: CGImage, tone known: Double? = nil) -> (image: CGImage, tone: Double)? {
        guard var data = RenderPipeline.pixels(of: image) else { return nil }
        let tone = known ?? Double(RenderPipeline.mainTone(data))
        // Every brightness once instead of every pixel.
        let tables = [color.blue, color.green, color.red].map { colour in (0...255).map { channel(Double($0) / 255, tone: tone, colour: colour) } }
        for index in stride(from: 0, to: data.count - 3, by: 4) where data[index + 3] > 0 {
            let alpha = Double(data[index + 3])
            let sum = 0.11 * Double(data[index]) + 0.59 * Double(data[index + 1]) + 0.30 * Double(data[index + 2])
            let light = min(255, Int(sum / alpha * 255))
            for part in 0..<3 { data[index + part] = UInt8(min(alpha, max(0, tables[part][light] * alpha))) }
        }
        return picture(data, like: image).map { ($0, tone) }
    }
}
