import Foundation
import KadrHost

// The part of Core Graphics that the shared code draws with. Every call is written down and drawn by the canvas of the window.

typealias CFString = NSString
typealias CFData = Data
typealias CFURL = URL
typealias CFDictionary = NSDictionary
typealias CFArray = NSArray

struct CGAffineTransform: Equatable, Sendable {
    var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0
    static let identity = CGAffineTransform()
}

final class CGColorSpace: @unchecked Sendable {
    static let sRGB = "sRGB"
    static let linearSRGB = "linearSRGB"
    init?(name: String) {}
}
func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB)! }

final class CGColor: Equatable, @unchecked Sendable {
    let red, green, blue, alpha: Double
    init(srgbRed red: Double, green: Double, blue: Double, alpha: Double) { (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha) }
    convenience init(gray: CGFloat, alpha: CGFloat) { self.init(srgbRed: gray, green: gray, blue: gray, alpha: alpha) }
    convenience init?(colorSpace: CGColorSpace, components: [CGFloat]) { self.init(srgbRed: components[0], green: components[1], blue: components[2], alpha: components.count > 3 ? components[3] : 1) }
    static func == (a: CGColor, b: CGColor) -> Bool { a.red == b.red && a.green == b.green && a.blue == b.blue && a.alpha == b.alpha }
}

enum CGImageAlphaInfo: UInt32 { case none, premultipliedLast, premultipliedFirst, noneSkipLast }
struct CGBitmapInfo: OptionSet, Sendable {
    let rawValue: UInt32
    static let byteOrder32Little = CGBitmapInfo(rawValue: 2 << 12)
}
enum CGColorRenderingIntent { case defaultIntent }
enum CGInterpolationQuality { case none, low, medium, high }
enum CGLineCap: Double { case butt, round, square }
enum CGLineJoin: Double { case miter, round, bevel }
enum CGBlendMode: Double { case normal, destinationIn, copy, clear, multiply, screen }
enum CGPathDrawingMode { case fill, stroke, fillStroke }

struct CGGradientDrawingOptions: OptionSet {
    let rawValue: Int
    static let drawsBeforeStartLocation = CGGradientDrawingOptions(rawValue: 1), drawsAfterEndLocation = CGGradientDrawingOptions(rawValue: 2)
}

final class CGGradient {
    let colors: [CGColor]
    let locations: [CGFloat]
    init?(colorsSpace: CGColorSpace?, colors: CFArray, locations: [CGFloat]?) {
        self.colors = colors.compactMap { $0 as? CGColor }
        self.locations = locations ?? []
    }
}

final class CGDataProvider {
    let data: Data
    init?(data: CFData) { self.data = data }
}

/// Pixels, or a picture that the window holds under a name
final class CGImage: @unchecked Sendable {
    let width, height: Int
    /// Premultiplied BGRA
    let bytes: [UInt8]?
    let key: String?

    init(width: Int, height: Int, key: String) { (self.width, self.height, self.key, bytes) = (width, height, key, nil) }
    init(width: Int, height: Int, bytes: [UInt8]) { (self.width, self.height, self.bytes, key) = (width, height, bytes, nil) }
    init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: CGBitmapInfo, provider: CGDataProvider, decode: UnsafePointer<CGFloat>?,
          shouldInterpolate: Bool, intent: CGColorRenderingIntent) {
        (self.width, self.height, key, bytes) = (width, height, nil, [UInt8](provider.data))
    }

    nonisolated(unsafe) private static var count = 0
    private var ownName: String?
    /// Pixels of our own get a name as well, so that the canvas can draw them.
    fileprivate var nameInWindow: String {
        if let name = key ?? ownName { return name }
        Self.count += 1
        let name = "own:\(Self.count)"
        ownName = name
        withUTF8(name) { text, length in (bytes ?? []).withUnsafeBytes { kadr_js_keep(text, length, $0.baseAddress, Int32(width), Int32(height)) } }
        return name
    }
    deinit { if let ownName { withUTF8(ownName) { kadr_js_keep($0, $1, nil, 0, 0) } } }

    func cropping(to rect: CGRect) -> CGImage? {
        let (x, y, w, h) = (Int(rect.minX), Int(rect.minY), Int(rect.width), Int(rect.height))
        guard x >= 0, y >= 0, w > 0, h > 0, x + w <= width, y + h <= height else { return nil }
        let all = pixels
        var part = [UInt8]()
        part.reserveCapacity(w * h * 4)
        for row in y..<y + h { part += all[(row * width + x) * 4..<(row * width + x + w) * 4] }
        return CGImage(width: w, height: h, bytes: part)
    }

    /// Premultiplied BGRA, whatever holds the picture
    var pixels: [UInt8] {
        if let bytes { return bytes }
        guard let key else { return [] }
        return [UInt8](unsafeUninitializedCapacity: width * height * 4) { buffer, count in
            count = width * height * 4
            withUTF8(key) { kadr_js_pixels($0, $1, buffer.baseAddress!) }
        }
    }
}

class CGPath {
    /// 0 move, 1 line, 2 square curve, 3 cube curve, 4 close
    fileprivate(set) var words: [Double] = []
    init() {}

    init(roundedRect rect: CGRect, cornerWidth: CGFloat, cornerHeight: CGFloat, transform: UnsafePointer<CGAffineTransform>?) {
        let radius = min(cornerWidth, rect.width / 2, rect.height / 2)
        // Distance of the control points of a quarter of a circle
        let k = radius * 0.5523
        let (l, r, b, t) = (rect.minX, rect.maxX, rect.minY, rect.maxY)
        words = [0, l + radius, b, 1, r - radius, b, 3, r - radius + k, b, r, b + radius - k, r, b + radius,
                 1, r, t - radius, 3, r, t - radius + k, r - radius + k, t, r - radius, t,
                 1, l + radius, t, 3, l + radius - k, t, l, t - radius + k, l, t - radius,
                 1, l, b + radius, 3, l, b + radius - k, l + radius - k, b, l + radius, b, 4]
    }
    convenience init(rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) { self.init(roundedRect: rect, cornerWidth: 0, cornerHeight: 0, transform: nil) }
}

final class CGMutablePath: CGPath {
    func move(to p: CGPoint) { words += [0, p.x, p.y] }
    func addLine(to p: CGPoint) { words += [1, p.x, p.y] }
    func addLines(between points: [CGPoint]) { for (index, point) in points.enumerated() { index == 0 ? move(to: point) : addLine(to: point) } }
    func addQuadCurve(to p: CGPoint, control c: CGPoint) { words += [2, c.x, c.y, p.x, p.y] }
    func addCurve(to p: CGPoint, control1 a: CGPoint, control2 b: CGPoint) { words += [3, a.x, a.y, b.x, b.y, p.x, p.y] }
    func closeSubpath() { words.append(4) }
}

/// Numbers of the commands; `canvas.js` knows the same ones.
enum CanvasCommand: Double {
    case save = 1, restore, translate, scale, fillColor, strokeColor, lineWidth, lineCap, lineJoin, alpha, shadow, path, fill, stroke, clip, text, blend, layer, endLayer, gradient, picture, clear, quality
}

final class CGContext {
    let width, height: Int
    private let target: UnsafeMutableRawPointer?
    private var words: [Double] = []
    private var texts = Data()
    private var path: [Double] = []
    private var isDrawn = false
    var textMatrix = CGAffineTransform.identity
    var textPosition = CGPoint.zero
    var interpolationQuality = CGInterpolationQuality.medium

    init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {
        guard width > 0, height > 0 else { return nil }
        (target, self.width, self.height, isRGBA) = (data, width, height, bitmapInfo == CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    private let isRGBA: Bool

    deinit {
        guard let target else { return }
        run(target)
        guard isRGBA else { return }
        let bytes = target.assumingMemoryBound(to: UInt8.self)
        for at in stride(from: 0, to: width * height * 4, by: 4) { (bytes[at], bytes[at + 2]) = (bytes[at + 2], bytes[at]) }
    }

    private func run(_ target: UnsafeMutableRawPointer) {
        guard !isDrawn else { return }
        isDrawn = true
        texts.append(0)
        words.withUnsafeBufferPointer { words in
            texts.withUnsafeBytes { texts in
                withUnsafePointer(to: 0.0) { empty in _ = kadr_js_draw(words.baseAddress ?? empty, Int32(words.count), texts.baseAddress!, Int32(texts.count), Int32(width), Int32(height), target) }
            }
        }
    }

    func makeImage() -> CGImage? {
        CGImage(width: width, height: height, bytes: [UInt8](unsafeUninitializedCapacity: width * height * 4) { buffer, count in
            count = width * height * 4
            run(UnsafeMutableRawPointer(buffer.baseAddress!))
            isDrawn = false
        })
    }

    private func add(_ command: CanvasCommand, _ values: Double...) { words.append(command.rawValue); words += values }
    /// Place and length of a text among all of them
    func note(_ text: String) -> (Double, Double) {
        let start = texts.count
        texts.append(contentsOf: Array(text.utf8))
        return (Double(start), Double(texts.count - start))
    }
    func letters(_ values: [Double]) { words.append(CanvasCommand.text.rawValue); words += values }

    func saveGState() { add(.save) }
    func restoreGState() { add(.restore) }
    func translateBy(x: CGFloat, y: CGFloat) { add(.translate, x, y) }
    func scaleBy(x: CGFloat, y: CGFloat) { add(.scale, x, y) }
    func setFillColor(_ c: CGColor) { add(.fillColor, c.red, c.green, c.blue, c.alpha) }
    func setStrokeColor(_ c: CGColor) { add(.strokeColor, c.red, c.green, c.blue, c.alpha) }
    func setLineWidth(_ width: CGFloat) { add(.lineWidth, width) }
    func setLineCap(_ cap: CGLineCap) { add(.lineCap, cap.rawValue) }
    func setLineJoin(_ join: CGLineJoin) { add(.lineJoin, join.rawValue) }
    func setAlpha(_ alpha: CGFloat) { add(.alpha, alpha) }
    func setBlendMode(_ mode: CGBlendMode) { add(.blend, mode.rawValue) }
    func setShadow(offset: CGSize, blur: CGFloat, color: CGColor?) { add(.shadow, offset.width, offset.height, blur, color?.red ?? 0, color?.green ?? 0, color?.blue ?? 0, color?.alpha ?? 0) }

    func addPath(_ new: CGPath) { path += new.words }
    func move(to p: CGPoint) { path += [0, p.x, p.y] }
    func addLine(to p: CGPoint) { path += [1, p.x, p.y] }
    func closePath() { path.append(4) }
    func addRect(_ rect: CGRect) { path += CGPath(rect: rect, transform: nil).words }
    private func finish(_ command: CanvasCommand) {
        words += [CanvasCommand.path.rawValue, Double(path.count)]
        words += path
        words.append(command.rawValue)
        path.removeAll(keepingCapacity: true)
    }
    func fillPath() { finish(.fill) }
    func strokePath() { finish(.stroke) }
    func clip() { finish(.clip) }
    func clip(to rect: CGRect) { path = CGPath(rect: rect, transform: nil).words; finish(.clip) }
    func fill(_ rect: CGRect) { path = CGPath(rect: rect, transform: nil).words; finish(.fill) }
    func clear(_ rect: CGRect) { add(.clear, rect.minX, rect.minY, rect.width, rect.height) }
    private func ellipse(_ rect: CGRect) { path = CGPath(roundedRect: rect, cornerWidth: rect.width / 2, cornerHeight: rect.height / 2, transform: nil).words }
    func fillEllipse(in rect: CGRect) { ellipse(rect); finish(.fill) }
    func strokeEllipse(in rect: CGRect) { ellipse(rect); finish(.stroke) }

    func beginTransparencyLayer(auxiliaryInfo: CFDictionary?) { add(.layer) }
    func endTransparencyLayer() { add(.endLayer) }
    func drawLinearGradient(_ gradient: CGGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions) {
        words += [CanvasCommand.gradient.rawValue, start.x, start.y, end.x, end.y, Double(gradient.colors.count)]
        for (index, color) in gradient.colors.enumerated() { words += [gradient.locations.indices.contains(index) ? gradient.locations[index] : Double(index), color.red, color.green, color.blue, color.alpha] }
    }
    func draw(_ image: CGImage, in rect: CGRect) {
        let (start, length) = note(image.nameInWindow)
        add(.picture, start, length, rect.minX, rect.minY, rect.width, rect.height)
    }
}

// MARK: Picture files

let kCGImageSourceCreateThumbnailFromImageAlways: CFString = "always", kCGImageSourceCreateThumbnailWithTransform: CFString = "transform", kCGImageSourceThumbnailMaxPixelSize: CFString = "size"

final class CGImageSource {
    let key: String
    let data: Data?
    init(key: String, data: Data?) { (self.key, self.data) = (key, data) }

    func open(limit: Int = 0) -> CGImage? {
        var size: [Int32] = [0, 0]
        let name = limit > 0 ? "\(key)#\(limit)" : key
        let state = withUTF8(name) { text, length in
            if let data { return data.withUnsafeBytes { kadr_js_picture(text, length, $0.baseAddress, Int32($0.count), Int32(limit), DispatchQueue.isAhead ? 1 : 0, &size) } }
            return kadr_js_picture(text, length, nil, 0, Int32(limit), DispatchQueue.isAhead ? 1 : 0, &size)
        }
        return state == 1 ? CGImage(width: Int(size[0]), height: Int(size[1]), key: name) : nil
    }
}
func CGImageSourceCreateWithURL(_ url: CFURL, _ options: CFDictionary?) -> CGImageSource? { FileManager.default.fileExists(atPath: url.path) ? CGImageSource(key: url.path, data: nil) : nil }
func CGImageSourceCreateWithData(_ data: CFData, _ options: CFDictionary?) -> CGImageSource? {
    // The same bytes are the same picture.
    var hash: UInt64 = 14_695_981_039_346_656_037
    data.withUnsafeBytes { bytes in
        let step = max(1, bytes.count / 4096)
        for index in stride(from: 0, to: bytes.count, by: step) { hash = (hash ^ UInt64(bytes[index])) &* 1_099_511_628_211 }
        for byte in bytes.suffix(64) { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
    }
    return CGImageSource(key: "data:\(data.count)-\(hash)", data: data)
}
func CGImageSourceCreateThumbnailAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CGImage? { source.open(limit: (options?["size"] as? NSNumber)?.intValue ?? options?["size"] as? Int ?? 0) }
func CGImageSourceCreateImageAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CGImage? { source.open() }
