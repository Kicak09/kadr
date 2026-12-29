import Foundation
import KadrHost

// Metal as the shared renderer uses it. Every call is written on a tape that the window plays on the graphics processor.
// The kernels have the same names and the same data; `shaders.wgsl` holds them.

extension simd_float3x3 {
    init(rows: [SIMD3<Float>]) { self.init(columns: (SIMD3(rows[0].x, rows[1].x, rows[2].x), SIMD3(rows[0].y, rows[1].y, rows[2].y), SIMD3(rows[0].z, rows[1].z, rows[2].z))) }
}
let matrix_identity_float3x3 = simd_float3x3(columns: (SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)))

/// Work for the graphics processor: numbers of 32 bits, and the bytes they point to
struct Tape {
    nonisolated(unsafe) static var shared = Tape()
    enum Step: Int32 { case make = 1, drop, write, dispatch, frame, dropFrame }
    var words: [Int32] = []
    var bytes: [UInt8] = []
    mutating func add(_ step: Step, _ values: [Int32]) { words.append(step.rawValue); words += values }
    mutating func note(_ data: UnsafeRawBufferPointer) -> Int32 {
        while bytes.count % 16 != 0 { bytes.append(0) }
        let start = bytes.count
        bytes.append(contentsOf: data)
        return Int32(start)
    }
    mutating func clear() { words.removeAll(keepingCapacity: true); if bytes.capacity > 60_000_000 { bytes = [] } else { bytes.removeAll(keepingCapacity: true) } }
}

enum MTLPixelFormat: UInt, Sendable { case bgra8Unorm = 1, rgba16Float, r16Float, r8Unorm, rg8Unorm, r16Unorm, rg16Unorm }
struct MTLTextureUsage: OptionSet, Sendable { let rawValue: UInt; static let shaderRead = MTLTextureUsage(rawValue: 1), shaderWrite = MTLTextureUsage(rawValue: 2) }
enum MTLStorageMode { case shared, `private` }
enum MTLTextureType { case type2D, type3D }
enum MTLGPUFamily { case apple4 }
struct MTLSize { var width, height, depth: Int }
struct MTLRegion { var x, y, z, width, height, depth: Int }
func MTLRegionMake2D(_ x: Int, _ y: Int, _ width: Int, _ height: Int) -> MTLRegion { MTLRegion(x: x, y: y, z: 0, width: width, height: height, depth: 1) }
func MTLRegionMake3D(_ x: Int, _ y: Int, _ z: Int, _ width: Int, _ height: Int, _ depth: Int) -> MTLRegion { MTLRegion(x: x, y: y, z: z, width: width, height: height, depth: depth) }

final class MTLTextureDescriptor {
    var textureType = MTLTextureType.type2D, pixelFormat = MTLPixelFormat.bgra8Unorm, width = 1, height = 1, depth = 1, usage: MTLTextureUsage = .shaderRead, storageMode = MTLStorageMode.private
    static func texture2DDescriptor(pixelFormat: MTLPixelFormat, width: Int, height: Int, mipmapped: Bool) -> MTLTextureDescriptor {
        let result = MTLTextureDescriptor()
        (result.pixelFormat, result.width, result.height) = (pixelFormat, width, height)
        return result
    }
}

protocol MTLTexture: AnyObject {
    var id: Int32 { get }
    var width: Int { get }
    var height: Int { get }
    var depth: Int { get }
    var pixelFormat: MTLPixelFormat { get }
}
extension MTLTexture {
    func replace(region: MTLRegion, mipmapLevel: Int, withBytes bytes: UnsafeRawPointer, bytesPerRow: Int) { replace(region: region, mipmapLevel: 0, slice: 0, withBytes: bytes, bytesPerRow: bytesPerRow, bytesPerImage: 0) }
    func replace(region: MTLRegion, mipmapLevel: Int, slice: Int, withBytes bytes: UnsafeRawPointer, bytesPerRow: Int, bytesPerImage: Int) {
        let start = Tape.shared.note(UnsafeRawBufferPointer(start: bytes, count: bytesPerRow * region.height * region.depth))
        Tape.shared.add(.write, [id, Int32(region.x), Int32(region.y), Int32(region.z), Int32(region.width), Int32(region.height), Int32(region.depth), Int32(bytesPerRow), start])
    }
}

final class TapeTexture: MTLTexture {
    let id: Int32, width, height, depth: Int, pixelFormat: MTLPixelFormat
    private let isOwned: Bool
    nonisolated(unsafe) private static var count: Int32 = 0

    init(_ d: MTLTextureDescriptor) {
        Self.count += 1
        (id, width, height, depth, pixelFormat, isOwned) = (Self.count, d.width, d.height, d.depth, d.pixelFormat, true)
        Tape.shared.add(.make, [id, Int32(width), Int32(height), Int32(depth), Int32(pixelFormat.rawValue), Int32(d.usage.rawValue)])
    }
    /// One plane of a frame that the window has decoded
    init(frame: CVPixelBuffer, plane: Int, format: MTLPixelFormat) {
        Self.count += 1
        (id, width, height, depth, pixelFormat, isOwned) = (Self.count, plane == 0 ? frame.width : (frame.width + 1) / 2, plane == 0 ? frame.height : (frame.height + 1) / 2, 1, format, false)
        Tape.shared.add(.frame, [id, frame.id, Int32(plane)])
    }
    deinit { Tape.shared.add(.drop, [id, isOwned ? 1 : 0]) }
}

protocol MTLFunction: AnyObject { var name: String { get } }
protocol MTLComputePipelineState: AnyObject { var number: Int32 { get }; var threadExecutionWidth: Int { get }; var maxTotalThreadsPerThreadgroup: Int { get } }
protocol MTLLibrary: AnyObject { func makeFunction(name: String) -> (any MTLFunction)? }
protocol MTLDevice: AnyObject {
    func makeTexture(descriptor: MTLTextureDescriptor) -> (any MTLTexture)?
    func makeComputePipelineState(function: any MTLFunction) throws -> any MTLComputePipelineState
    func supportsFamily(_ family: MTLGPUFamily) -> Bool
}
enum MTLDispatchType { case serial }
protocol MTLCommandQueue: AnyObject { func makeCommandBuffer() -> TapeCommands? }

final class TapeKernel: MTLFunction, MTLComputePipelineState {
    let name: String, number: Int32
    let threadExecutionWidth = 8, maxTotalThreadsPerThreadgroup = 64
    init(_ name: String) { (self.name, number) = (name, Int32(RenderStore.Kernel.allCases.firstIndex { $0.rawValue == name } ?? 0)) }
}

final class TapeDevice: MTLDevice, MTLCommandQueue, MTLLibrary {
    func makeTexture(descriptor: MTLTextureDescriptor) -> (any MTLTexture)? { TapeTexture(descriptor) }
    func makeComputePipelineState(function: any MTLFunction) throws -> any MTLComputePipelineState { TapeKernel(function.name) }
    func makeFunction(name: String) -> (any MTLFunction)? { TapeKernel(name) }
    func supportsFamily(_ family: MTLGPUFamily) -> Bool { true }
    func makeCommandBuffer() -> TapeCommands? { TapeCommands() }
}

final class TapeCommands {
    var error: (any Error)?
    func makeComputeCommandEncoder(dispatchType: MTLDispatchType) -> (any MTLComputeCommandEncoder)? { TapeEncoder() }
    func addCompletedHandler(_ handler: @escaping (TapeCommands) -> Void) { completed = handler }
    private var completed: ((TapeCommands) -> Void)?
    /// The tape is played in order, so to the shared code every picture is finished at once.
    func commit() { completed?(self) }
    func waitUntilCompleted() {}
}

protocol MTLComputeCommandEncoder: AnyObject {
    func setComputePipelineState(_ state: any MTLComputePipelineState)
    func setTexture(_ texture: (any MTLTexture)?, index: Int)
    func setBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int)
    func dispatchThreads(_ size: MTLSize, threadsPerThreadgroup: MTLSize)
    func dispatchThreadgroups(_ size: MTLSize, threadsPerThreadgroup: MTLSize)
    func endEncoding()
}

final class TapeEncoder: MTLComputeCommandEncoder {
    private var kernel: Int32 = 0
    private var textures = [Int32](repeating: 0, count: 5)
    private var buffers = [Int32](repeating: 0, count: 6)
    func setComputePipelineState(_ state: any MTLComputePipelineState) { kernel = state.number; textures = [0, 0, 0, 0, 0] }
    func setTexture(_ texture: (any MTLTexture)?, index: Int) { textures[index] = texture?.id ?? 0 }
    func setBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int) {
        buffers[index * 2] = Tape.shared.note(UnsafeRawBufferPointer(start: bytes, count: length))
        buffers[index * 2 + 1] = Int32(length)
    }
    func dispatchThreads(_ size: MTLSize, threadsPerThreadgroup: MTLSize) { Tape.shared.add(.dispatch, [kernel, Int32(size.width), Int32(size.height)] + textures + buffers) }
    func dispatchThreadgroups(_ size: MTLSize, threadsPerThreadgroup: MTLSize) {}
    func endEncoding() {}
}

// MARK: Frames

let kCVPixelFormatType_32BGRA = 1, kCVPixelFormatType_64RGBAHalf = 2, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange = 3, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange = 4
let kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange = 5, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange = 6, kCVPixelFormatType_OneComponent8 = 7
let kCVImageBufferYCbCrMatrixKey: CFString = "matrix", kCVImageBufferTransferFunctionKey: CFString = "transfer", kCVImageBufferColorPrimariesKey: CFString = "primaries"
let kCVImageBufferYCbCrMatrix_ITU_R_601_4: CFString = "smpte170m", kCVImageBufferYCbCrMatrix_ITU_R_2020: CFString = "bt2020-ncl"
let kCVImageBufferTransferFunction_ITU_R_2100_HLG: CFString = "hlg", kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ: CFString = "pq"
let kCVImageBufferColorPrimaries_ITU_R_2020: CFString = "bt2020", kCVImageBufferColorPrimaries_P3_D65: CFString = "smpte432"

/// A decoded frame that the window holds
final class CVPixelBuffer: @unchecked Sendable {
    let id: Int32, width, height, format: Int, colors: [String: String]
    init(id: Int32, width: Int, height: Int, format: Int, colors: [String: String] = [:]) { (self.id, self.width, self.height, self.format, self.colors) = (id, width, height, format, colors); if id > 0 { Self.living[id] = Living(buffer: self) } }
    deinit { if id > 0 { Tape.shared.add(.dropFrame, [id]); Self.living[id] = nil } }
    /// The silhouette in this frame, as soon as the window has found it
    var person: CVPixelBuffer??
    var isAsked = false
    struct Living { weak var buffer: CVPixelBuffer? }
    nonisolated(unsafe) static var living: [Int32: Living] = [:]
}
func CVPixelBufferGetWidth(_ b: CVPixelBuffer) -> Int { b.width }
func CVPixelBufferGetHeight(_ b: CVPixelBuffer) -> Int { b.height }
func CVPixelBufferGetPixelFormatType(_ b: CVPixelBuffer) -> Int { b.format }
func CVPixelBufferGetDataSize(_ b: CVPixelBuffer) -> Int { b.width * b.height * 4 }
func CVBufferCopyAttachment(_ b: CVPixelBuffer, _ key: CFString, _ mode: Int?) -> CFString? { b.colors[key as String].map { $0 as NSString } }

final class CVMetalTexture { let texture: any MTLTexture; init(_ texture: any MTLTexture) { self.texture = texture } }
func CVMetalTextureGetTexture(_ t: CVMetalTexture) -> (any MTLTexture)? { t.texture }

/// The only owner of the things of the graphics processor
final class MetalContext: @unchecked Sendable {
    static let shared: MetalContext? = MetalContext()
    private let tape = TapeDevice()
    var device: any MTLDevice { tape }
    var queue: any MTLCommandQueue { tape }
    private var madeStore: RenderStore?
    func texture(from buffer: CVPixelBuffer, plane: Int = 0, format: MTLPixelFormat) -> CVMetalTexture? { CVMetalTexture(TapeTexture(frame: buffer, plane: plane, format: format)) }
    func store() throws -> RenderStore {
        if let madeStore { return madeStore }
        let store = try RenderStore(device: tape, library: tape)
        madeStore = store
        return store
    }
    func releaseMemory() { madeStore?.purge() }
    func flushTextureCache() {}
}
