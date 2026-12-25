import Foundation

/// The curve of Apple Log on the processor, for pictures that are measured or shown small.
/// Same numbers as `appleLogToLinear` and `compressHDR` in the shaders.
enum AppleLog {
    static func linear(_ value: Float) -> Float {
        let r0: Float = -0.05641088
        let c: Float = 47.28711236
        let step: Float = 0.01 - r0
        if value >= c * step * step { return exp2((value - 0.69336945) / 0.08550479) - 0.00964052 }
        return (max(value, 0) / c).squareRoot() + r0
    }

    /// Code values in Rec.2020 to linear light in Rec.709, highlights fitted into 0...1.
    static func display(_ code: SIMD3<Float>) -> SIMD3<Float> {
        let (r, g, b) = (linear(code.x), linear(code.y), linear(code.z))
        let red: Float = 1.660491 * r - 0.587641 * g - 0.072850 * b
        let green: Float = -0.124550 * r + 1.132900 * g - 0.008349 * b
        let blue: Float = -0.018151 * r - 0.100579 * g + 1.118730 * b
        let color = SIMD3<Float>(max(red, 0), max(green, 0), max(blue, 0))
        let peak: Float = max(color.x, max(color.y, color.z))
        let knee: Float = 0.7
        guard peak > knee else { return color }
        let room: Float = 1 - knee
        let white: Float = (12 - knee) / room
        let t: Float = min((peak - knee) / room, white)
        let mapped: Float = knee + room * t * (1 + t / (white * white)) / (1 + t)
        let edge: Float = min(max((peak - 2) / 4, 0), 1)
        let washed: Float = edge * edge * (3 - 2 * edge) * 0.35
        return color * (mapped / peak * (1 - washed)) + SIMD3(repeating: mapped * washed)
    }

    static func encoded(_ linear: Float) -> Float { linear <= 0.0031308 ? linear * 12.92 : 1.055 * pow(linear, 1 / 2.4) - 0.055 }
}

#if canImport(CoreGraphics)
import CoreGraphics

extension AppleLog {
    /// The flat picture of a Log recording as it looks in the film.
    static func converted(_ image: CGImage) -> CGImage? {
        let (width, height) = (image.width, image.height)
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        // Drawn in its own colour space, so the code values arrive unchanged.
        guard let own = image.colorSpace, own.model == .rgb, let output = CGColorSpace(name: CGColorSpace.sRGB),
              let source = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: own, bitmapInfo: info),
              let target = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: output, bitmapInfo: info) else { return nil }
        source.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let from = source.data?.assumingMemoryBound(to: UInt8.self), let to = target.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for index in stride(from: 0, to: width * height * 4, by: 4) {
            let color = display(SIMD3(Float(from[index]), Float(from[index + 1]), Float(from[index + 2])) / 255)
            to[index] = UInt8(min(max(encoded(color.x), 0), 1) * 255 + 0.5)
            to[index + 1] = UInt8(min(max(encoded(color.y), 0), 1) * 255 + 0.5)
            to[index + 2] = UInt8(min(max(encoded(color.z), 0), 1) * 255 + 0.5)
            to[index + 3] = 255
        }
        return target.makeImage()
    }
}
#endif
