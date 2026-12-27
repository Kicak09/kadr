import CoreImage
import CoreVideo
import Metal

/// Carries a value the compiler cannot prove safe across an isolation boundary.
/// Used only where one side hands the value over and never touches it again.
struct Unchecked<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// The only owner of GPU objects. Everything is created once, never inside the frame loop.
final class MetalContext: @unchecked Sendable {
    static let shared: MetalContext? = MetalContext()

    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let library: any MTLLibrary
    let ciContext: CIContext
    private let textureCache: CVMetalTextureCache
    private let lock = NSLock()
    private let storeLock = NSLock()
    private var madeStore: RenderStore?

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { return nil }
        let usage = MTLTextureUsage.shaderRead.rawValue | MTLTextureUsage.shaderWrite.rawValue
        let attributes = [kCVMetalTextureUsage as String: usage]
        var cache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, attributes as CFDictionary, &cache) == kCVReturnSuccess,
              let cache else { return nil }
        self.device = device
        self.queue = queue
        self.library = library
        textureCache = cache
        ciContext = CIContext(mtlCommandQueue: queue, options: [.cacheIntermediates: false])
    }

    /// Zero-copy view of a pixel buffer plane. Keep the result alive until the GPU has finished.
    func texture(from buffer: CVPixelBuffer, plane: Int = 0, format: MTLPixelFormat) -> CVMetalTexture? {
        let isPlanar = CVPixelBufferIsPlanar(buffer)
        let width = isPlanar ? CVPixelBufferGetWidthOfPlane(buffer, plane) : CVPixelBufferGetWidth(buffer)
        let height = isPlanar ? CVPixelBufferGetHeightOfPlane(buffer, plane) : CVPixelBufferGetHeight(buffer)
        var texture: CVMetalTexture?
        lock.lock()
        defer { lock.unlock() }
        CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, textureCache, buffer, nil, format, width, height, plane, &texture)
        return texture
    }

    /// Kernels and pictures for every renderer. Two that start at the same time get the same ones.
    func store() throws -> RenderStore {
        try storeLock.withLock {
            if let madeStore { return madeStore }
            let store = try RenderStore(device: device, library: library)
            madeStore = store
            return store
        }
    }

    /// Drops everything that can be made again.
    func releaseMemory() {
        storeLock.withLock { madeStore }?.purge()
        flushTextureCache()
    }

    func flushTextureCache() {
        lock.lock()
        defer { lock.unlock() }
        CVMetalTextureCacheFlush(textureCache, 0)
    }
}

/// Reuses intermediate textures. Not thread-safe: each renderer owns one and works on one queue.
final class TexturePool {
    private struct Key: Hashable {
        var width: Int
        var height: Int
        var format: UInt
    }

    private let device: any MTLDevice
    private var free: [Key: [any MTLTexture]] = [:]
    private var used: [any MTLTexture] = []

    init(device: any MTLDevice) { self.device = device }

    func texture(width: Int, height: Int, format: MTLPixelFormat = .rgba16Float) -> (any MTLTexture)? {
        let key = Key(width: max(1, width), height: max(1, height), format: format.rawValue)
        if let texture = free[key]?.popLast() {
            used.append(texture)
            return texture
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: key.width, height: key.height, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        used.append(texture)
        return texture
    }

    /// Call after the frame was handed over. Only the graphics processor writes to these textures, one command buffer after the other,
    /// so the next frame may use them while this one is still being drawn.
    func recycle() {
        for texture in used {
            let key = Key(width: texture.width, height: texture.height, format: texture.pixelFormat.rawValue)
            // Two of a size are enough headroom; animated captions would otherwise leave many sizes behind.
            if free[key, default: []].count < 6 { free[key, default: []].append(texture) }
        }
        used.removeAll(keepingCapacity: true)
        if free.count > 24 { free.removeAll() }
    }

    func purge() { free.removeAll() }
}
