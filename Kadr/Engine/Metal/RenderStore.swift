import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Metal

/// Kernels, tables and pictures that every renderer needs. Made once and shared, so a new player item starts with everything at hand.
///
/// Textures are only written before they are handed out, so any number of queues can read them.
final class RenderStore: @unchecked Sendable {
    enum Kernel: String, CaseIterable {
        case decodeFrame, gaussianBlur, encodeOutput, motionBlur, transitionBlend, extractGlow, filmGrade
        case cutoutMatte, compositeBackdrop, matteTemporal, compositeText, compositeOverlay, filmEffect
    }

    /// A picture file as it is now: another file under the same name is another picture.
    struct File: Hashable, Sendable {
        let url: URL
        private let size: Int
        private let modified: Date?
        private let number: Int

        init?(_ url: URL) {
            guard let facts = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
            self.url = url
            size = (facts[.size] as? NSNumber)?.intValue ?? 0
            modified = facts[.modificationDate] as? Date
            number = (facts[.systemFileNumber] as? NSNumber)?.intValue ?? 0
        }
    }

    enum Key: Hashable, Sendable {
        case still(File)
        /// The file of a drawing that moves
        case drawing(File)
        /// One of its pictures
        case picture(File, Int)
        /// Its main object
        case object(File)
    }

    struct Still {
        var texture: any MTLTexture
        /// Brightness of the main tone
        var tone: Float
    }

    private struct Drawing {
        var picture: MovingPicture?
        var rest: [UInt8] = []
        var width = 0
        var height = 0
    }

    let kernels: [Kernel: any MTLComputePipelineState]
    /// Changes no colour
    let identityLUT: any MTLTexture
    private let device: any MTLDevice

    // Guarded by `lock`, which is also signalled when something is finished.
    private let lock = NSCondition()
    private var stills = LimitedCache<Key, Still>(limit: 200_000_000)
    private var pictures = LimitedCache<Key, (any MTLTexture)?>(limit: 100_000_000)
    private var drawings = LimitedCache<Key, Drawing>(limit: 40_000_000)
    private var objects = LimitedCache<Key, CVPixelBuffer?>(limit: 24_000_000)
    /// The newest ones last; film and shots may use different tables.
    private var tables: [(lut: CubeLUT, texture: any MTLTexture)] = []
    /// Being made right now
    private var working: Set<Key> = []
    /// Waiting to be made ahead of time
    private var asked: Set<Key> = []
    private let reader = DispatchQueue(label: "kadr.pictures", qos: .userInitiated)

    init(device: any MTLDevice, library: any MTLLibrary) throws {
        self.device = device
        var kernels: [Kernel: any MTLComputePipelineState] = [:]
        for kernel in Kernel.allCases {
            guard let function = library.makeFunction(name: kernel.rawValue) else { throw RenderPipeline.RenderError.pipeline }
            kernels[kernel] = try device.makeComputePipelineState(function: function)
        }
        self.kernels = kernels
        // Corners of the RGB cube, red changes fastest.
        let identity: [Float] = [0, 0, 0, 1, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1, 0, 1,
                                 0, 0, 1, 1, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1]
        guard let texture = Self.makeLUT(size: 2, values: identity, device: device) else { throw RenderPipeline.RenderError.resource }
        identityLUT = texture
    }

    /// Drops everything that can be made again.
    func purge() {
        lock.withLock {
            stills.removeAll()
            pictures.removeAll()
            drawings.removeAll()
            objects.removeAll()
            tables.removeAll()
        }
    }

    // MARK: Pictures

    func still(_ file: File) -> Still? { value(.still(file), \.stills) { self.readStill(file.url) } }

    /// One picture of a drawing that moves; `nil` when the file has no such picture
    func picture(_ file: File, _ number: Int) -> (any MTLTexture)? { value(.picture(file, number), \.pictures) { self.readPicture(file, number) } ?? nil }

    /// The main object of a photo or screenshot; `nil` when there is none
    func object(_ file: File) -> CVPixelBuffer? {
        value(.object(file), \.objects) {
            let mask = PersonSegmenter.object(in: file.url)
            return (mask, mask.map(CVPixelBufferGetDataSize) ?? 0)
        } ?? nil
    }

    /// Reads what will be needed soon, away from the render queue.
    func prepare(_ keys: [Key]) {
        let fresh = lock.withLock { keys.filter { !isKnown($0) && !working.contains($0) && asked.insert($0).inserted } }
        for key in fresh {
            reader.async {
                autoreleasepool {
                    guard self.lock.withLock({ !self.isKnown(key) }) else { return }
                    switch key {
                    case .still(let file): _ = self.still(file)
                    case .drawing(let file): _ = self.drawing(file)
                    // A file with a single picture shows that one instead.
                    case .picture(let file, let number): if self.picture(file, number) == nil { _ = self.still(file) }
                    case .object(let file): _ = self.object(file)
                    }
                }
                self.lock.withLock { _ = self.asked.remove(key) }
            }
        }
    }

    /// Whether the picture is there, so that nobody has to wait for it
    func isReady(_ key: Key) -> Bool { lock.withLock { isKnown(key) } }

    private func isKnown(_ key: Key) -> Bool {
        switch key {
        case .still: stills.contains(key)
        case .drawing: drawings.contains(key)
        case .picture: pictures.contains(key)
        case .object: objects.contains(key)
        }
    }

    /// Looks it up or makes it. Two queues that want the same thing do not make it twice: the second one waits.
    private func value<Value>(_ key: Key, _ cache: ReferenceWritableKeyPath<RenderStore, LimitedCache<Key, Value>>, make: () -> (Value, size: Int)?) -> Value? {
        lock.lock()
        while true {
            if let known = self[keyPath: cache].value(for: key) {
                lock.unlock()
                return known
            }
            guard working.contains(key) else { break }
            lock.wait()
        }
        working.insert(key)
        lock.unlock()
        let made = make()
        lock.lock()
        working.remove(key)
        if let made { self[keyPath: cache].insert(made.0, for: key, size: made.size) }
        lock.broadcast()
        lock.unlock()
        return made?.0
    }

    private func readStill(_ url: URL) -> (Still, size: Int)? {
        // The thumbnail API applies the EXIF orientation and never decodes more pixels than needed.
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 2600]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let data = RenderPipeline.pixels(of: image), let texture = Self.texture(device, image.width, image.height) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: data, bytesPerRow: image.width * 4)
        return (Still(texture: texture, tone: RenderPipeline.mainTone(data)), data.count)
    }

    private func drawing(_ file: File) -> Drawing? {
        value(.drawing(file), \.drawings) {
            guard let data = try? Data(contentsOf: file.url) else { return nil }
            guard let picture = MovingPicture(data), let rest = Self.pixels(of: data) else { return (Drawing(), 1) }
            return (Drawing(picture: picture, rest: rest.bytes, width: rest.width, height: rest.height), rest.bytes.count + data.count)
        }
    }

    /// The drawing at rest with the part that differs
    private func readPicture(_ file: File, _ number: Int) -> ((any MTLTexture)?, size: Int)? {
        guard let drawing = drawing(file) else { return nil }
        guard let parts = drawing.picture?.parts, parts.indices.contains(number) else { return (nil, 1) }
        guard let texture = Self.texture(device, drawing.width, drawing.height) else { return nil }
        let part = parts[number]
        texture.replace(region: MTLRegionMake2D(0, 0, drawing.width, drawing.height), mipmapLevel: 0, withBytes: drawing.rest, bytesPerRow: drawing.width * 4)
        if !part.data.isEmpty, let piece = Self.pixels(of: part.data), part.x + piece.width <= drawing.width, part.y + piece.height <= drawing.height {
            texture.replace(region: MTLRegionMake2D(part.x, part.y, piece.width, piece.height), mipmapLevel: 0, withBytes: piece.bytes, bytesPerRow: piece.width * 4)
        }
        return (texture, drawing.width * drawing.height * 4)
    }

    private static func pixels(of data: Data) -> (bytes: [UInt8], width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return RenderPipeline.pixels(of: image).map { ($0, image.width, image.height) }
    }

    /// A texture that is filled by the processor
    static func texture(_ device: any MTLDevice, _ width: Int, _ height: Int, format: MTLPixelFormat = .bgra8Unorm) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        return device.makeTexture(descriptor: descriptor)
    }

    // MARK: Colour tables

    func table(for lut: CubeLUT) -> (any MTLTexture)? {
        if let known = lock.withLock({ tables.last { $0.lut == lut }?.texture }) { return known }
        guard let texture = Self.makeLUT(size: lut.size, values: lut.values, device: device) else { return nil }
        lock.withLock {
            tables.append((lut, texture))
            if tables.count > 8 { tables.removeFirst() }
        }
        return texture
    }

    private static func makeLUT(size: Int, values: [Float], device: any MTLDevice) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        // Half floats are filterable on every device; 32-bit float textures are not.
        descriptor.pixelFormat = .rgba16Float
        descriptor.width = size
        descriptor.height = size
        descriptor.depth = size
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        let half = values.map { Float16($0) }
        half.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            texture.replace(region: MTLRegionMake3D(0, 0, 0, size, size, size), mipmapLevel: 0, slice: 0,
                            withBytes: base, bytesPerRow: size * 8, bytesPerImage: size * size * 8)
        }
        return texture
    }
}
