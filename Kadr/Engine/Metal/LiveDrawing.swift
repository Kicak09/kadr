import CoreGraphics
import Foundation
import Metal

/// A drawing that the app makes itself for every moment of its clip, instead of showing the picture file.
/// Preview, export, tiles, timeline and "W filmie" all draw it through this one place.
enum LiveDrawing: Hashable, Sendable {
    /// - delay: seconds that the entrance of the element hides
    case chart(ChartSpec, isInk: Bool, delay: Double)
    /// - lead, exit: seconds before the first stroke, and those in which the element leaves
    case writing(InkDrawing, lead: Double, exit: Double)

    /// What differs between two moments. Equal numbers are equal pictures, so a drawing that rests is not drawn again.
    /// - Parameter local: seconds since the element came
    func phases(local: Double, duration: Double) -> [Double] {
        switch self {
        case .chart(let spec, _, let delay): spec.parts(local: local, duration: duration, delay: delay)
        case .writing(let ink, let lead, let exit): [InkTiming(ink).written(at: local, of: duration, lead: lead, exit: exit)]
        }
    }

    /// - Parameter context: empty, origin top left, y down
    func draw(_ phases: [Double], in context: CGContext, size: CGSize) {
        switch self {
        case .chart(let spec, let isInk, _): ChartDrawing(spec: spec, isInk: isInk).draw(phases, in: context, size: size)
        case .writing:
            guard let picture = image(phases, width: Int(size.width), height: Int(size.height)) else { return }
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            context.draw(picture, in: CGRect(origin: .zero, size: size))
        }
    }

    /// Seconds until nothing changes any more
    var length: Double {
        switch self {
        case .chart(let spec, _, let delay): spec.growth + delay
        case .writing(let ink, let lead, _): ink.pace == .still ? 0 : lead + (ink.pace == .timed ? ink.seconds : InkTiming(ink).total)
        }
    }

    /// Brightness of the colour that covers most: a tint of the whole element becomes exactly that one
    var tone: Double {
        switch self {
        case .chart(let spec, let isInk, _):
            let colors = ChartDrawing.colors(spec, isInk: isInk)
            let color = spec.ground == .none ? colors.main : colors.ground
            return max(color.red * 0.3 + color.green * 0.59 + color.blue * 0.11, 0.08)
        case .writing(let ink, _, _): return ink.tone
        }
    }

    /// The finished drawing
    var rest: [Double] { phases(local: 86_400, duration: 86_400) }

    private static let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    /// Premultiplied BGRA
    func pixels(_ phases: [Double], width: Int, height: Int) -> [UInt8]? {
        if case .writing(let ink, _, _) = self {
            guard width > 0, height > 0 else { return nil }
            let raster = InkRaster(ink, width: width, height: height, from: phases.first ?? 0)
            _ = raster.write(until: phases.first ?? 0)
            return raster.copy(raster.whole)
        }
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: Self.info) else { return false }
            draw(phases, turning: context, width, height)
            return true
        }
        return isDrawn ? data : nil
    }

    /// For lists and files
    func image(_ phases: [Double], width: Int, height: Int) -> CGImage? {
        if case .writing = self {
            guard let data = pixels(phases, width: width, height: height), let provider = CGDataProvider(data: Data(data) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: Self.info),
                           provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: Self.info) else { return nil }
        draw(phases, turning: context, width, height)
        return context.makeImage()
    }

    private func draw(_ phases: [Double], turning context: CGContext, _ width: Int, _ height: Int) {
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        draw(phases, in: context, size: CGSize(width: width, height: height))
    }
}

extension OverlayClip {
    /// `nil` = the picture file is shown
    var live: LiveDrawing? {
        if let chart { return .chart(chart, isInk: isInk == true, delay: motion.entrance == .none ? 0 : motion.length * 0.7) }
        if let writing { return .writing(writing, lead: writingLead, exit: writingExit) }
        return nil
    }
}

/// Textures of live drawings for one renderer. One that rests is drawn once; one that moves writes over its last picture.
final class LiveTextures {
    private struct Known {
        var id: UUID
        var drawing: LiveDrawing
        var phases: [Double]
        var texture: any MTLTexture
        var frame: Int
        /// Goes on with the handwriting where the last picture ended
        var raster: InkRaster?
    }

    private let device: any MTLDevice
    /// The ones used last stand at the end.
    private var known: [Known] = []

    init(device: any MTLDevice) { self.device = device }

    func removeAll() { known.removeAll() }

    /// As many pixels as the crop shows, so that lines are neither blurred nor jagged
    static func size(of clip: OverlayClip, source: SourceGeometry, for content: (width: Int, height: Int)) -> (width: Int, height: Int) {
        let crop = clip.crop ?? .full
        let scale = max(Double(content.width) / max(crop.width, 0.05) / source.naturalWidth, Double(content.height) / max(crop.height, 0.05) / source.naturalHeight)
        // Handwriting may cover the whole of a 4K film.
        let limit = min(1, (clip.writing == nil ? 2600 : 5200) / (max(source.naturalWidth, source.naturalHeight) * scale))
        return (max(2, Int((source.naturalWidth * scale * limit).rounded())), max(2, Int((source.naturalHeight * scale * limit).rounded())))
    }

    /// The drawing at a moment, in the proportion of its picture file; `nil` for every other clip
    /// - Parameters:
    ///   - content: texture that will show it, after the crop
    ///   - frame: number of the picture being made; a texture used in it is not written again
    ///   - settle: waits until a picture is finished, before a texture that it shows is written over
    func texture(of clip: OverlayClip, at time: Double, source: SourceGeometry, for content: any MTLTexture, frame: Int, settle: (Int) -> Void = { _ in }) -> (any MTLTexture)? {
        guard let drawing = clip.live, source.naturalWidth > 0, source.naturalHeight > 0 else { return nil }
        let (width, height) = Self.size(of: clip, source: source, for: (content.width, content.height))
        let phases = drawing.phases(local: time - clip.start, duration: clip.duration)
        func fits(_ item: Known) -> Bool { item.texture.width == width && item.texture.height == height }
        if let index = known.lastIndex(where: { $0.drawing == drawing && $0.phases == phases && fits($0) }) {
            var item = known.remove(at: index)
            item.frame = frame
            known.append(item)
            return item.texture
        }
        let old = known.firstIndex { $0.id == clip.id && $0.frame != frame && fits($0) }
        if let old { settle(known[old].frame) }
        if case .writing(let ink, _, _) = drawing { return written(ink, drawing, phases, width, height, clip.id, old, frame) }
        guard let texture = old.map({ known.remove(at: $0).texture }) ?? RenderStore.texture(device, width, height),
              let data = drawing.pixels(phases, width: width, height: height) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        known.append(Known(id: clip.id, drawing: drawing, phases: phases, texture: texture, frame: frame))
        if known.count > 10, let last = known.firstIndex(where: { $0.frame != frame }) { known.remove(at: last) }
        return texture
    }

    /// Only what was written since the last picture goes to the texture. After a jump back it goes on from the nearest picture that was kept.
    private func written(_ ink: InkDrawing, _ drawing: LiveDrawing, _ phases: [Double], _ width: Int, _ height: Int, _ id: UUID, _ old: Int?, _ frame: Int) -> (any MTLTexture)? {
        let last = old.map { known.remove(at: $0) }
        guard let texture = last?.texture ?? RenderStore.texture(device, width, height), let moment = phases.first else { return nil }
        let goesOn = last?.drawing == drawing && moment >= (last?.phases.first ?? .infinity)
        let raster = (goesOn ? last?.raster : nil) ?? InkRaster(ink, width: width, height: height, from: moment)
        if let region = raster.write(until: moment) {
            texture.replace(region: MTLRegionMake2D(region.left, region.top, region.width, region.height), mipmapLevel: 0, withBytes: raster.copy(region), bytesPerRow: region.width * 4)
        }
        // The texture keeps what is finished.
        known.append(Known(id: id, drawing: drawing, phases: phases, texture: texture, frame: frame, raster: raster.isFinished ? nil : raster))
        if known.count > 10, let last = known.firstIndex(where: { $0.frame != frame }) { known.remove(at: last) }
        return texture
    }
}
