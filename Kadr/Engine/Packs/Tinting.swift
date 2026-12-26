import CoreGraphics
import Foundation

/// The colour of an element for small pictures in lists: the same rule as in `MatteAndOverlay.metal`.
enum Tinting {
    /// The main tone becomes the colour; darker parts go to black, lighter ones to white.
    static func channel(_ light: Double, tone: Double, colour: Double) -> Double {
        light <= tone ? colour * (light / tone) : colour + (1 - colour) * (light - tone) / max(1 - tone, 0.01)
    }

    /// - Parameter tone: main tone of the drawing at rest, so all pictures of a movement get the same colour
    static func apply(_ color: RGBAColor, to image: CGImage, tone known: Double? = nil) -> (image: CGImage, tone: Double)? {
        guard var data = RenderPipeline.pixels(of: image), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let tone = known ?? Double(RenderPipeline.mainTone(data))
        // Every brightness once instead of every pixel.
        let tables = [color.blue, color.green, color.red].map { colour in (0...255).map { channel(Double($0) / 255, tone: tone, colour: colour) } }
        for index in stride(from: 0, to: data.count - 3, by: 4) where data[index + 3] > 0 {
            let alpha = Double(data[index + 3])
            let sum = 0.11 * Double(data[index]) + 0.59 * Double(data[index + 1]) + 0.30 * Double(data[index + 2])
            let light = min(255, Int(sum / alpha * 255))
            for part in 0..<3 { data[index + part] = UInt8(min(alpha, max(0, tables[part][light] * alpha))) }
        }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: Data(data) as CFData),
              let result = CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: image.width * 4, space: space, bitmapInfo: info,
                                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return (result, tone)
    }
}
