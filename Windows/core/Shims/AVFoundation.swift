import Foundation

// The part of AVFoundation that puts a film together. The composition stays a plain list; the window plays and exports it.

struct CMTime: Comparable, Hashable, Sendable {
    typealias Value = Int64
    var value: Int64, timescale: Int32
    static let zero = CMTime(value: 0, timescale: 90_000)
    init(value: Int64, timescale: Int32) { (self.value, self.timescale) = (value, timescale) }
    init(seconds: Double, preferredTimescale: Int32) { self.init(value: Int64((seconds * Double(preferredTimescale)).rounded()), timescale: preferredTimescale) }
    var seconds: Double { Double(value) / Double(timescale) }
    var isValid: Bool { timescale > 0 }
    static func < (a: CMTime, b: CMTime) -> Bool { a.value * Int64(b.timescale) < b.value * Int64(a.timescale) }
    static func == (a: CMTime, b: CMTime) -> Bool { a.value * Int64(b.timescale) == b.value * Int64(a.timescale) }
    static func + (a: CMTime, b: CMTime) -> CMTime { a.timescale == b.timescale ? CMTime(value: a.value + b.value, timescale: a.timescale) : CMTime(seconds: a.seconds + b.seconds, preferredTimescale: 90_000) }
    static func - (a: CMTime, b: CMTime) -> CMTime { a.timescale == b.timescale ? CMTime(value: a.value - b.value, timescale: a.timescale) : CMTime(seconds: a.seconds - b.seconds, preferredTimescale: 90_000) }
}
typealias CMTimeValue = Int64
typealias CMTimeScale = Int32
typealias CMPersistentTrackID = Int32
let kCMPersistentTrackID_Invalid: Int32 = 0
struct CMTimeRange: Hashable, Sendable {
    var start, duration: CMTime
    init(start: CMTime, duration: CMTime) { (self.start, self.duration) = (start, duration) }
    init(start: CMTime, end: CMTime) { (self.start, duration) = (start, end - start) }
    var end: CMTime { start + duration }
}

enum AVMediaType: Sendable { case video, audio }
class AVAsset: @unchecked Sendable {}
final class AVURLAsset: AVAsset, @unchecked Sendable {
    let url: URL
    init(url: URL) { self.url = url }
}

/// A track of a file
class AVAssetTrack: @unchecked Sendable {
    let url: URL?, mediaType: AVMediaType
    init(url: URL?, mediaType: AVMediaType) { (self.url, self.mediaType) = (url, mediaType) }
}

final class AVMutableCompositionTrack: AVAssetTrack, @unchecked Sendable {
    /// Seconds
    struct Segment: Codable { var file: String; var sourceStart, sourceDuration, start, duration: Double }
    let trackID: Int32
    fileprivate(set) var segments: [(source: CMTimeRange, target: CMTimeRange, file: String)] = []
    init(id: Int32, _ type: AVMediaType) { trackID = id; super.init(url: nil, mediaType: type) }

    func insertTimeRange(_ range: CMTimeRange, of track: AVAssetTrack, at start: CMTime) throws { segments.append((range, CMTimeRange(start: start, duration: range.duration), track.url?.path ?? "")) }
    func scaleTimeRange(_ range: CMTimeRange, toDuration duration: CMTime) {
        guard let index = segments.lastIndex(where: { $0.target.start == range.start }) else { return }
        segments[index].target.duration = duration
    }
    var plan: [Segment] { segments.map { Segment(file: $0.file, sourceStart: $0.source.start.seconds, sourceDuration: $0.source.duration.seconds, start: $0.target.start.seconds, duration: $0.target.duration.seconds) } }
}

class AVComposition: AVAsset, @unchecked Sendable { fileprivate(set) var tracks: [AVMutableCompositionTrack] = [] }
final class AVMutableComposition: AVComposition, @unchecked Sendable {
    func addMutableTrack(withMediaType type: AVMediaType, preferredTrackID: Int32) -> AVMutableCompositionTrack? {
        let track = AVMutableCompositionTrack(id: Int32(tracks.count + 1), type)
        tracks.append(track)
        return track
    }
}

enum AVAudioTimePitchAlgorithm { case spectral }
final class AVMutableAudioMixInputParameters: @unchecked Sendable {
    struct Ramp: Codable { var start, end: Double; var from, to: Float }
    let trackID: Int32
    var audioTimePitchAlgorithm = AVAudioTimePitchAlgorithm.spectral
    private(set) var ramps: [Ramp] = []
    init(track: AVMutableCompositionTrack) { trackID = track.trackID }
    func setVolume(_ volume: Float, at time: CMTime) { ramps.append(Ramp(start: time.seconds, end: time.seconds, from: volume, to: volume)) }
    func setVolumeRamp(fromStartVolume from: Float, toEndVolume to: Float, timeRange: CMTimeRange) { ramps.append(Ramp(start: timeRange.start.seconds, end: timeRange.end.seconds, from: from, to: to)) }
}
class AVAudioMix: @unchecked Sendable { var inputParameters: [AVMutableAudioMixInputParameters] = [] }
final class AVMutableAudioMix: AVAudioMix, @unchecked Sendable {}

// MARK: Sound files

let AVFormatIDKey = "id", AVSampleRateKey = "rate", AVNumberOfChannelsKey = "channels", AVLinearPCMBitDepthKey = "bits", AVLinearPCMIsFloatKey = "float", AVLinearPCMIsBigEndianKey = "big", kAudioFormatLinearPCM = 1
typealias AVAudioFrameCount = UInt32
typealias AVAudioChannelCount = UInt32
enum AVAudioCommonFormat { case pcmFormatFloat32 }
final class AVAudioFormat { let sampleRate: Double, channels: Int; init?(commonFormat: AVAudioCommonFormat, sampleRate: Double, channels: AVAudioChannelCount, interleaved: Bool) { (self.sampleRate, self.channels) = (sampleRate, Int(channels)) } }
final class AVAudioPCMBuffer {
    let channels: Int
    var frameLength: AVAudioFrameCount = 0
    let floatChannelData: UnsafeMutablePointer<UnsafeMutablePointer<Float>>?
    init?(pcmFormat: AVAudioFormat, frameCapacity: AVAudioFrameCount) {
        channels = pcmFormat.channels
        let data = UnsafeMutablePointer<UnsafeMutablePointer<Float>>.allocate(capacity: channels)
        for channel in 0..<channels { data[channel] = .allocate(capacity: Int(frameCapacity)) }
        floatChannelData = data
    }
    deinit { if let floatChannelData { for channel in 0..<channels { floatChannelData[channel].deallocate() }; floatChannelData.deallocate() } }
}

/// Writes a WAVE file whatever its name says; everything that reads sound here looks at the content.
final class AVAudioFile {
    private let handle: FileHandle
    private let url: URL, channels: Int, rate: Int, isFloat: Bool
    private var size = 0

    init(forWriting url: URL, settings: [String: Any], commonFormat: AVAudioCommonFormat, interleaved: Bool) throws {
        self.url = url
        channels = settings[AVNumberOfChannelsKey] as? Int ?? 1
        rate = Int(settings[AVSampleRateKey] as? Double ?? 48_000)
        isFloat = settings[AVLinearPCMIsFloatKey] as? Bool ?? false
        try Data(count: 44).write(to: url)
        handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try writeHead()
    }

    private func writeHead() throws {
        var head = Data()
        func add<Number: FixedWidthInteger>(_ value: Number) { withUnsafeBytes(of: value.littleEndian) { head.append(contentsOf: $0) } }
        let width = isFloat ? 4 : 2
        head.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36 + size)); head.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16))
        add(UInt16(isFloat ? 3 : 1)); add(UInt16(channels)); add(UInt32(rate)); add(UInt32(rate * channels * width)); add(UInt16(channels * width)); add(UInt16(width * 8))
        head.append(contentsOf: Array("data".utf8)); add(UInt32(size))
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: head)
        try handle.seekToEnd()
    }

    // Reading only asks for the length.
    private(set) var length: Int64 = 0
    var processingFormat: AVAudioFormat { AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(rate), channels: AVAudioChannelCount(channels), interleaved: true)! }
    var fileFormat: AVAudioFormat { processingFormat }
    private var isReading = false
    /// Known as soon as the window has looked into the file, which it does for everything in the film.
    init(forReading url: URL) throws {
        guard let seconds = SoundLengths.shared.length(of: url) else { throw KadrError.noAudioTrack }
        (self.url, channels, rate, isFloat, isReading) = (url, 2, 48_000, true, true)
        length = Int64(seconds * 48_000)
        handle = FileHandle.nullDevice
    }

    func write(from buffer: AVAudioPCMBuffer) throws {
        guard let data = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        var bytes = Data(capacity: frames * channels * 4)
        for frame in 0..<frames {
            for channel in 0..<channels {
                let value = data[channel][frame]
                if isFloat { withUnsafeBytes(of: value) { bytes.append(contentsOf: $0) } } else { withUnsafeBytes(of: Int16(max(-1, min(1, value)) * 32767)) { bytes.append(contentsOf: $0) } }
            }
        }
        try handle.write(contentsOf: bytes)
        size += bytes.count
    }

    deinit {
        guard !isReading else { return }
        try? writeHead()
        try? handle.close()
    }
}

/// Reads a sound of any format in pieces, as interleaved samples of the wanted rate.
enum AudioFileReader {
    static func read(_ url: URL, sampleRate: Double, channels: Int, range: TimeSpan? = nil, handler: ([Float]) throws -> Void) async throws {
        let from = max(0, range?.start ?? 0)
        var time = from
        let step = 20.0
        while time < range?.end ?? .infinity {
            try Task.checkCancellation()
            let end = min(time + step, range?.end ?? .infinity)
            let data: Data
            do { data = try await Host.ask("sound", ["file": url.path, "from": time, "to": end, "rate": sampleRate, "channels": channels]) } catch { throw KadrError.noAudioTrack }
            guard !data.isEmpty else { break }
            try handler(data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) })
            if Double(data.count / 4 / channels) < (end - time) * sampleRate - sampleRate * 0.1 { break }
            time = end
        }
    }
}

/// A piece of sound on its way through the shared limiter
final class CMSampleBuffer {
    var bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
}
let noErr = 0
func CMSampleBufferGetDataBuffer(_ buffer: CMSampleBuffer) -> CMSampleBuffer? { buffer }
func CMBlockBufferGetDataLength(_ buffer: CMSampleBuffer) -> Int { buffer.bytes.count }
func CMBlockBufferCopyDataBytes(_ buffer: CMSampleBuffer, atOffset: Int, dataLength: Int, destination: UnsafeMutableRawPointer) -> Int {
    buffer.bytes.copyBytes(to: UnsafeMutableRawBufferPointer(start: destination, count: dataLength))
    return noErr
}
@discardableResult func CMBlockBufferReplaceDataBytes(with source: UnsafeRawPointer, blockBuffer: CMSampleBuffer, offsetIntoDestination: Int, dataLength: Int) -> Int {
    blockBuffer.bytes = Data(bytes: source, count: dataLength)
    return noErr
}
