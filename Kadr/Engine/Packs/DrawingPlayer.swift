import CoreGraphics
import Foundation
import ImageIO

/// Small pictures of a drawing that moves, for the lists. The film itself is drawn by `RenderPipeline`.
actor DrawingPlayer {
    private let picture: MovingPicture
    private let rest: CGImage
    private let size: CGSize

    init?(url: URL, maximumSize: Int) {
        guard let data = try? Data(contentsOf: url), let picture = MovingPicture(data), let source = CGImageSourceCreateWithData(data as CFData, nil),
              let rest = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let scale = min(1, Double(maximumSize) / Double(max(rest.width, rest.height)))
        (self.picture, self.rest, size) = (picture, rest, CGSize(width: max(1, (Double(rest.width) * scale).rounded()), height: max(1, (Double(rest.height) * scale).rounded())))
    }

    /// Reads the file away from the main thread.
    static func open(_ url: URL, maximumSize: Int) async -> DrawingPlayer? {
        await Task.detached { DrawingPlayer(url: url, maximumSize: maximumSize) }.value
    }

    func frame(_ number: Int) -> Unchecked<CGImage>? {
        guard picture.parts.indices.contains(number), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(rest, in: CGRect(origin: .zero, size: size))
        let part = picture.parts[number]
        if !part.data.isEmpty, let source = CGImageSourceCreateWithData(part.data as CFData, nil), let piece = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let (x, y) = (size.width / Double(rest.width), size.height / Double(rest.height))
            let place = CGRect(x: Double(part.x) * x, y: Double(rest.height - part.y - piece.height) * y, width: Double(piece.width) * x, height: Double(piece.height) * y)
            context.clear(place)
            context.draw(piece, in: place)
        }
        return context.makeImage().map { Unchecked($0) }
    }
}
